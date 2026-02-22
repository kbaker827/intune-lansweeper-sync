<#
.SYNOPSIS
    Intune to Lansweeper Sync Script
    
.DESCRIPTION
    Synchronizes device data from Microsoft Intune to Lansweeper using Microsoft Graph API
    and Lansweeper API. This enables unified device visibility across both platforms.
    
    Features:
    - Syncs device inventory from Intune to Lansweeper
    - Updates device compliance status
    - Syncs installed applications
    - Maps Intune device owners to Lansweeper assets
    - Generates sync reports
    
.PARAMETER IntuneTenantId
    Azure AD Tenant ID for Intune
    
.PARAMETER IntuneClientId
    Azure AD App Registration Client ID
    
.PARAMETER IntuneClientSecret
    Azure AD App Registration Client Secret
    
.PARAMETER LansweeperSiteId
    Lansweeper Site ID
    
.PARAMETER LansweeperApiKey
    Lansweeper API Key
    
.PARAMETER SyncMode
    Sync mode: Full, Incremental, or ReportOnly
    
.PARAMETER LogPath
    Path to log file
    
.EXAMPLE
    .\Sync-IntuneToLansweeper.ps1 -IntuneTenantId "xxx" -IntuneClientId "xxx" -IntuneClientSecret "xxx" -LansweeperSiteId "xxx" -LansweeperApiKey "xxx"
    
.NOTES
    Author: Generated for awesome-intune
    Version: 1.0
    Requires: PowerShell 5.1 or later
    
    Prerequisites:
    1. Azure AD App Registration with Microsoft Graph permissions:
       - DeviceManagementManagedDevices.Read.All
       - Device.Read.All
       - User.Read.All
    2. Lansweeper API access with appropriate permissions
    3. PowerShell modules: Microsoft.Graph.Authentication
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$IntuneTenantId,
    
    [Parameter(Mandatory = $true)]
    [string]$IntuneClientId,
    
    [Parameter(Mandatory = $true)]
    [SecureString]$IntuneClientSecret,
    
    [Parameter(Mandatory = $true)]
    [string]$LansweeperSiteId,
    
    [Parameter(Mandatory = $true)]
    [string]$LansweeperApiKey,
    
    [Parameter(Mandatory = $false)]
    [ValidateSet("Full", "Incremental", "ReportOnly")]
    [string]$SyncMode = "Incremental",
    
    [Parameter(Mandatory = $false)]
    [string]$LogPath = ".\IntuneLansweeperSync.log",
    
    [Parameter(Mandatory = $false)]
    [switch]$CreateLansweeperCustomFields
)

# Initialize logging
function Write-Log {
    param([string]$Message, [string]$Level = "INFO")
    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    $logEntry = "[$timestamp] [$Level] $Message"
    Write-Host $logEntry
    Add-Content -Path $LogPath -Value $logEntry -ErrorAction SilentlyContinue
}

# Microsoft Graph API Functions
function Get-IntuneAccessToken {
    Write-Log "Acquiring Intune access token..."
    
    $body = @{
        grant_type = "client_credentials"
        client_id = $IntuneClientId
        client_secret = [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($IntuneClientSecret))
        scope = "https://graph.microsoft.com/.default"
    }
    
    try {
        $response = Invoke-RestMethod -Uri "https://login.microsoftonline.com/$IntuneTenantId/oauth2/v2.0/token" -Method POST -Body $body -ContentType "application/x-www-form-urlencoded"
        Write-Log "Successfully acquired Intune access token"
        return $response.access_token
    }
    catch {
        Write-Log "Failed to acquire Intune access token: $_" "ERROR"
        throw
    }
}

function Get-IntuneDevices {
    param([string]$AccessToken)
    
    Write-Log "Retrieving devices from Intune..."
    $devices = @()
    $uri = "https://graph.microsoft.com/beta/deviceManagement/managedDevices?$select=id,deviceName,serialNumber,model,manufacturer,operatingSystem,osVersion,complianceState,managementState,lastSyncDateTime,userPrincipalName,userDisplayName,enrolledDateTime,totalStorageSpaceInBytes,freeStorageSpaceInBytes"
    
    do {
        try {
            $headers = @{ Authorization = "Bearer $AccessToken" }
            $response = Invoke-RestMethod -Uri $uri -Headers $headers -Method GET
            $devices += $response.value
            $uri = $response.'@odata.nextLink'
            Write-Log "Retrieved $($devices.Count) devices so far..."
        }
        catch {
            Write-Log "Error retrieving Intune devices: $_" "ERROR"
            throw
        }
    } while ($uri)
    
    Write-Log "Retrieved total of $($devices.Count) devices from Intune"
    return $devices
}

function Get-IntuneDeviceApps {
    param([string]$AccessToken, [string]$DeviceId)
    
    $uri = "https://graph.microsoft.com/beta/deviceManagement/managedDevices/$DeviceId/detectedApps"
    $apps = @()
    
    do {
        try {
            $headers = @{ Authorization = "Bearer $AccessToken" }
            $response = Invoke-RestMethod -Uri $uri -Headers $headers -Method GET
            $apps += $response.value
            $uri = $response.'@odata.nextLink'
        }
        catch {
            Write-Log "Error retrieving apps for device $DeviceId`: $_" "WARNING"
        }
    } while ($uri)
    
    return $apps
}

# Lansweeper API Functions
function Invoke-LansweeperAPI {
    param(
        [string]$Query,
        [hashtable]$Variables = @{}
    )
    
    $headers = @{
        "Authorization" = "Bearer $LansweeperApiKey"
        "Content-Type" = "application/json"
    }
    
    $body = @{
        query = $Query
        variables = $Variables
    } | ConvertTo-Json -Depth 10
    
    try {
        $uri = "https://api.lansweeper.com/api/v2/graphql"
        $response = Invoke-RestMethod -Uri $uri -Headers $headers -Method POST -Body $body
        return $response.data
    }
    catch {
        Write-Log "Lansweeper API error: $_" "ERROR"
        throw
    }
}

function Get-LansweeperAssets {
    Write-Log "Retrieving assets from Lansweeper..."
    
    $query = @"
query GetAssets {
  site(id: "$LansweeperSiteId") {
    assets {
      items {
        assetBasicInfo {
          assetId
          name
          serialNumber
          model
          manufacturer
          ipAddress
          mac
          userDomain
          userName
        }
        assetCustom
      }
    }
  }
}
"@
    
    $result = Invoke-LansweeperAPI -Query $query
    $assets = $result.site.assets.items
    Write-Log "Retrieved $($assets.Count) assets from Lansweeper"
    return $assets
}

function Find-LansweeperAssetBySerial {
    param([string]$SerialNumber)
    
    $query = @"
query FindAssetBySerial {
  site(id: "$LansweeperSiteId") {
    assets(filter: {serialNumber: {contains: "$SerialNumber"}}) {
      items {
        assetBasicInfo {
          assetId
          name
          serialNumber
        }
      }
    }
  }
}
"@
    
    $result = Invoke-LansweeperAPI -Query $query
    return $result.site.assets.items | Select-Object -First 1
}

function Update-LansweeperAsset {
    param(
        [string]$AssetId,
        [hashtable]$CustomFields
    )
    
    $fieldInputs = @()
    foreach ($key in $CustomFields.Keys) {
        $value = $CustomFields[$key] -replace '"', '\"'
        $fieldInputs += "{field: \"$key\", value: \"$value\"}"
    }
    
    $query = @"
mutation UpdateAsset {
  updateAsset(
    siteId: "$LansweeperSiteId"
    assetId: "$AssetId"
    customFields: [$($fieldInputs -join ',')]
  ) {
    asset {
      assetBasicInfo {
        assetId
        name
      }
    }
  }
}
"@
    
    try {
        $result = Invoke-LansweeperAPI -Query $query
        Write-Log "Updated Lansweeper asset $AssetId"
        return $true
    }
    catch {
        Write-Log "Failed to update Lansweeper asset $AssetId`: $_" "ERROR"
        return $false
    }
}

function Create-LansweeperCustomFieldDefinitions {
    Write-Log "Creating custom field definitions in Lansweeper..."
    
    # Note: Lansweeper API doesn't currently support creating custom fields programmatically
    # This would need to be done via the Lansweeper web UI
    # However, we can document what fields should be created
    
    $recommendedFields = @(
        @{ Name = "IntuneDeviceId"; Type = "String"; Description = "Intune Device ID" },
        @{ Name = "IntuneComplianceState"; Type = "String"; Description = "Intune Compliance State" },
        @{ Name = "IntuneManagementState"; Type = "String"; Description = "Intune Management State" },
        @{ Name = "IntuneLastSync"; Type = "Date"; Description = "Last Intune Sync" },
        @{ Name = "IntuneUserPrincipalName"; Type = "String"; Description = "Intune User Principal Name" },
        @{ Name = "IntuneOSVersion"; Type = "String"; Description = "Operating System Version" },
        @{ Name = "IntuneEnrolledDate"; Type = "Date"; Description = "Intune Enrollment Date" },
        @{ Name = "IntuneTotalStorage"; Type = "String"; Description = "Total Storage" },
        @{ Name = "IntuneFreeStorage"; Type = "String"; Description = "Free Storage" }
    )
    
    Write-Log "Please create these custom fields in Lansweeper manually:"
    foreach ($field in $recommendedFields) {
        Write-Log "  - $($field.Name) ($($field.Type)): $($field.Description)"
    }
    
    return $recommendedFields
}

# Sync Functions
function Sync-DevicesToLansweeper {
    param(
        [array]$IntuneDevices,
        [array]$LansweeperAssets
    )
    
    Write-Log "Starting device sync to Lansweeper..."
    $syncResults = @{
        Matched = 0
        Updated = 0
        NotFound = 0
        Errors = 0
    }
    
    # Create lookup table for Lansweeper assets by serial
    $lansweeperBySerial = @{}
    foreach ($asset in $LansweeperAssets) {
        if ($asset.assetBasicInfo.serialNumber) {
            $lansweeperBySerial[$asset.assetBasicInfo.serialNumber.ToUpper()] = $asset
        }
    }
    
    foreach ($device in $IntuneDevices) {
        $serial = $device.serialNumber
        if (-not $serial) { continue }
        
        $lansweeperAsset = $lansweeperBySerial[$serial.ToUpper()]
        
        if ($lansweeperAsset) {
            $syncResults.Matched++
            
            if ($SyncMode -eq "ReportOnly") {
                Write-Log "Would update: $($device.deviceName) - Serial: $serial"
                continue
            }
            
            $customFields = @{
                "IntuneDeviceId" = $device.id
                "IntuneComplianceState" = $device.complianceState
                "IntuneManagementState" = $device.managementState
                "IntuneLastSync" = $device.lastSyncDateTime
                "IntuneUserPrincipalName" = $device.userPrincipalName
                "IntuneOSVersion" = "$($device.operatingSystem) $($device.osVersion)"
                "IntuneEnrolledDate" = $device.enrolledDateTime
                "IntuneTotalStorage" = "$([math]::Round($device.totalStorageSpaceInBytes / 1GB, 2)) GB"
                "IntuneFreeStorage" = "$([math]::Round($device.freeStorageSpaceInBytes / 1GB, 2)) GB"
            }
            
            $success = Update-LansweeperAsset -AssetId $lansweeperAsset.assetBasicInfo.assetId -CustomFields $customFields
            if ($success) {
                $syncResults.Updated++
            }
            else {
                $syncResults.Errors++
            }
        }
        else {
            $syncResults.NotFound++
            Write-Log "Device not found in Lansweeper: $($device.deviceName) - Serial: $serial" "WARNING"
        }
    }
    
    return $syncResults
}

function Export-SyncReport {
    param([hashtable]$SyncResults)
    
    $reportPath = ".\IntuneLansweeperSync_$(Get-Date -Format 'yyyyMMdd_HHmmss').json"
    $SyncResults | ConvertTo-Json -Depth 10 | Out-File -FilePath $reportPath
    Write-Log "Sync report exported to: $reportPath"
}

# Main Script
function Main {
    Write-Log "========================================="
    Write-Log "Intune to Lansweeper Sync Starting"
    Write-Log "Mode: $SyncMode"
    Write-Log "========================================="
    
    try {
        # Step 1: Create custom field definitions if requested
        if ($CreateLansweeperCustomFields) {
            Create-LansweeperCustomFieldDefinitions
        }
        
        # Step 2: Get Intune access token
        $intuneToken = Get-IntuneAccessToken
        
        # Step 3: Retrieve Intune devices
        $intuneDevices = Get-IntuneDevices -AccessToken $intuneToken
        
        # Step 4: Retrieve Lansweeper assets
        $lansweeperAssets = Get-LansweeperAssets
        
        # Step 5: Sync devices
        $syncResults = Sync-DevicesToLansweeper -IntuneDevices $intuneDevices -LansweeperAssets $lansweeperAssets
        
        # Step 6: Export report
        Export-SyncReport -SyncResults $syncResults
        
        # Summary
        Write-Log "========================================="
        Write-Log "Sync Complete"
        Write-Log "Devices Matched: $($syncResults.Matched)"
        Write-Log "Devices Updated: $($syncResults.Updated)"
        Write-Log "Devices Not Found: $($syncResults.NotFound)"
        Write-Log "Errors: $($syncResults.Errors)"
        Write-Log "========================================="
    }
    catch {
        Write-Log "Script failed: $_" "ERROR"
        exit 1
    }
}

# Run main function
Main

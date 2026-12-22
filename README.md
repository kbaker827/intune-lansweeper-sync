# Intune-Lansweeper-Sync

[![Buy Me a Coffee](https://cdn.buymeacoffee.com/buttons/v2/default-yellow.png)](https://buymeacoffee.com/goofoo)

PowerShell script to synchronize device data from Microsoft Intune to Lansweeper using Microsoft Graph API and Lansweeper GraphQL API.

## 🎯 Features

- **Device Inventory Sync** - Sync device details from Intune to Lansweeper
- **Compliance Status** - Update device compliance state in Lansweeper
- **Storage Information** - Sync total/free storage space
- **User Mapping** - Map Intune device owners to Lansweeper assets
- **Incremental Sync** - Only sync changed devices
- **Full Reporting** - Generate detailed sync reports

## 📋 Prerequisites

### Azure AD App Registration (for Intune)

1. Go to [Azure Portal](https://portal.azure.com) > Azure Active Directory > App registrations
2. Create new registration:
   - Name: `IntuneLansweeperSync`
   - Supported account types: Single tenant
3. Add API permissions:
   - Microsoft Graph > Application permissions:
     - `DeviceManagementManagedDevices.Read.All`
     - `Device.Read.All`
     - `User.Read.All`
   - Grant admin consent
4. Create client secret (copy the value)

### Lansweeper API Access

1. Go to Lansweeper web console > Configuration > API
2. Generate API token
3. Note your Site ID from the URL or API settings

### PowerShell Requirements

```powershell
# Install Microsoft Graph module (optional, script uses REST)
Install-Module Microsoft.Graph.Authentication -Scope CurrentUser
```

## 🚀 Usage

### Basic Usage

```powershell
$secureSecret = ConvertTo-SecureString "YourClientSecret" -AsPlainText -Force

.\Sync-IntuneToLansweeper.ps1 `
    -IntuneTenantId "your-tenant-id" `
    -IntuneClientId "your-client-id" `
    -IntuneClientSecret $secureSecret `
    -LansweeperSiteId "your-site-id" `
    -LansweeperApiKey "your-api-key"
```

### Report Only Mode (Safe Test)

```powershell
.\Sync-IntuneToLansweeper.ps1 `
    -IntuneTenantId "xxx" `
    -IntuneClientId "xxx" `
    -IntuneClientSecret $secureSecret `
    -LansweeperSiteId "xxx" `
    -LansweeperApiKey "xxx" `
    -SyncMode ReportOnly
```

### Create Custom Fields First

```powershell
.\Sync-IntuneToLansweeper.ps1 `
    -IntuneTenantId "xxx" `
    -IntuneClientId "xxx" `
    -IntuneClientSecret $secureSecret `
    -LansweeperSiteId "xxx" `
    -LansweeperApiKey "xxx" `
    -CreateLansweeperCustomFields
```

## 🔧 Lansweeper Custom Fields

The script uses these custom fields in Lansweeper (create them manually):

| Field Name | Type | Description |
|------------|------|-------------|
| `IntuneDeviceId` | String | Intune Device ID |
| `IntuneComplianceState` | String | Compliance State (compliant/noncompliant) |
| `IntuneManagementState` | String | Management State |
| `IntuneLastSync` | Date | Last Intune Sync Time |
| `IntuneUserPrincipalName` | String | Primary User UPN |
| `IntuneOSVersion` | String | OS Version |
| `IntuneEnrolledDate` | Date | Enrollment Date |
| `IntuneTotalStorage` | String | Total Storage |
| `IntuneFreeStorage` | String | Free Storage |

## 📊 Sync Modes

- **Full** - Sync all devices (default)
- **Incremental** - Only sync changed devices (not yet implemented, acts as Full)
- **ReportOnly** - Show what would be synced without making changes

## 📁 Output

- **Log file**: `IntuneLansweeperSync.log`
- **Report**: `IntuneLansweeperSync_YYYYMMDD_HHmmss.json`

## 🔒 Security

- Client secrets are handled as SecureString
- API keys are passed via headers
- No credentials are logged
- Use Azure Key Vault for production secrets

## 🛠️ Troubleshooting

### "Failed to acquire Intune access token"
- Verify tenant ID, client ID, and client secret
- Check that admin consent was granted for API permissions

### "Device not found in Lansweeper"
- Device must exist in Lansweeper with matching serial number
- Lansweeper discovery must have run first

### "Lansweeper API error"
- Verify API key is valid
- Check Site ID is correct
- Ensure API access is enabled in Lansweeper

## 📈 Integration with Awesome-Intune

This script complements the [awesome-intune](https://github.com/kbaker827/awesome-intune) repository by providing a practical integration solution for help desk scenarios.

## 🤝 Contributing

Contributions welcome! Please submit issues and pull requests.

## 📄 License

MIT License

## 🙏 Credits

- Microsoft Graph API documentation
- Lansweeper GraphQL API documentation
- Part of the awesome-intune ecosystem

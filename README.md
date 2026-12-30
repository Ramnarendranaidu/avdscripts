# New Teams on AVD: Intune deployment

PowerShell scripts that install, upgrade, detect and remove new Microsoft Teams on Azure Virtual Desktop session hosts through an Intune Win32 app.

> **Status:** not yet tested. Pilot on one session host before wider rollout.

## Files

| File | Purpose |
|---|---|
| `Install-Teams.ps1` | Installs or upgrades new Teams, the Teams Meeting Add-in, WebRTC Redirector and WebView2; sets `IsWVDEnvironment`; removes classic Teams |
| `Detect-Teams.ps1` | Intune custom detection script |
| `Uninstall-Teams.ps1` | Removes new Teams, the Meeting Add-in and WebRTC Redirector |

## Requirements

- 64-bit Windows 10 2004 (build 19041) or later, or Windows 11
- Scripts run as SYSTEM
- Internet access from session hosts to Microsoft download URLs

## Package

Put the install and uninstall scripts in one folder, then run:

```cmd
IntuneWinAppUtil.exe -c C:\Pkg\Teams -s Install-Teams.ps1 -o C:\Pkg\Out
```

## Intune Win32 app settings

**Install command**

```cmd
%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Install-Teams.ps1
```

**Uninstall command**

```cmd
%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Uninstall-Teams.ps1
```

| Setting | Value |
|---|---|
| Install behavior | System |
| Restart behavior | Determine behavior based on return codes |
| Detection | Custom script `Detect-Teams.ps1`, run as 32-bit: **No** |
| Assignment | Required, device group of session hosts |

## Upgrades

Raise `$MinVersion` in `Detect-Teams.ps1` and update the detection script in Intune. Hosts below that version rerun the install. Otherwise Teams auto-update handles new versions, unless disabled.

## Exit codes (install)

| Code | Meaning |
|---|---|
| 0 | Success |
| 3010 | Success, restart needed |
| 1 | Failed |

The uninstall script returns 0 or 1.

## Logs

Located in `C:\ProgramData\Microsoft\IntuneManagementExtension\Logs`:

- `Teams-Install.log`
- `Teams-Uninstall.log`
- `Teams-WebRTC-MSI.log`

## Notes

- Run during a maintenance window with hosts drained.
- Close classic Outlook before uninstalling. Uninstall also deletes users' Teams cache.
- WebRTC optimization for Windows endpoints reached end of support on October 1, 2026 and stops working on April 1, 2027. Confirm users show **AVD SlimCore Media Optimized** in Teams.
- With golden images, install Teams in the image and use Intune to catch drift.

## Reference

- [Install Teams for VDI (Microsoft Learn)](https://learn.microsoft.com/en-us/microsoftteams/teams-client-vdi-requirements-deploy)

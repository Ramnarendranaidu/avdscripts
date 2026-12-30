# Intune detection: exit 0 with output = installed. Anything else = not installed.
# To force an upgrade, raise $MinVersion and update the detection script in Intune.
$MinVersion = [version]'24193.1805.3040.8975'

$pkg = Get-AppxProvisionedPackage -Online | Where-Object DisplayName -eq 'MSTeams'
$wvd = (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Teams' -ErrorAction SilentlyContinue).IsWVDEnvironment
$msi = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
                        'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*' -ErrorAction SilentlyContinue
$tma = $msi | Where-Object DisplayName -match 'Teams Meeting Add-in'
$rtc = $msi | Where-Object DisplayName -match 'WebRTC Redirector'

if ($pkg -and [version]$pkg.Version -ge $MinVersion -and $wvd -eq 1 -and $tma -and $rtc) {
    Write-Output "Teams $($pkg.Version) detected"
    exit 0
}
exit 1

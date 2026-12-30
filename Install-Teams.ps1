<#
  Installs or upgrades new Teams (machine-wide), the Teams Meeting Add-in,
  WebRTC Redirector and WebView2 on AVD session hosts. Intune Win32 app, runs as SYSTEM.
  Exit codes: 0 = success, 3010 = success (restart needed), 1 = failed.
#>
$ErrorActionPreference = 'Stop'
$ProgressPreference    = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$LogDir  = "$env:ProgramData\Microsoft\IntuneManagementExtension\Logs"
$WorkDir = "$env:SystemRoot\Temp\msteams_intune"
$Reboot  = $false
New-Item -ItemType Directory -Path $LogDir, $WorkDir -Force | Out-Null
Start-Transcript -Path "$LogDir\Teams-Install.log" -Append | Out-Null

function Get-MicrosoftFile ($Uri, $Name) {
    $path = Join-Path $WorkDir $Name
    Invoke-WebRequest -Uri $Uri -OutFile $path -UseBasicParsing
    $sig = Get-AuthenticodeSignature $path
    if ($sig.Status -ne 'Valid' -or $sig.SignerCertificate.Subject -notmatch 'O=Microsoft Corporation') {
        throw "Signature check failed for $Name"
    }
    return $path
}

function Invoke-Installer ($File, $Arguments, [int[]]$Ok = @(0)) {
    Write-Host "Running: $File $Arguments"
    $p = Start-Process -FilePath $File -ArgumentList $Arguments -Wait -PassThru
    Write-Host "Exit code: $($p.ExitCode)"
    if ($p.ExitCode -in 3010, 1641) { $script:Reboot = $true; return }
    if ($p.ExitCode -notin $Ok) { throw "$File failed with exit code $($p.ExitCode)" }
}

# Registry-based lookup (avoids Win32_Product, which can trigger MSI repairs)
function Get-InstalledMsi ($NamePattern) {
    Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
                     'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*' -ErrorAction SilentlyContinue |
        Where-Object { $_.DisplayName -match $NamePattern -and $_.PSChildName -match '^\{.+\}$' }
}

try {
    # 1. Download everything first, so a network failure leaves the host unchanged
    $bootstrapper = Get-MicrosoftFile 'https://go.microsoft.com/fwlink/?linkid=2243204&clcid=0x409' 'teamsbootstrapper.exe'
    $webRtc       = Get-MicrosoftFile 'https://aka.ms/msrdcwebrtcsvc/msi' 'MsRdcWebRTCSvc_x64.msi'

    # 2. WebView2 runtime
    $wv2Key = 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\EdgeUpdate\Clients\{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}'
    if (-not (Test-Path $wv2Key)) {
        $wv2 = Get-MicrosoftFile 'https://go.microsoft.com/fwlink/p/?LinkId=2124703' 'MicrosoftEdgeWebView2Setup.exe'
        Invoke-Installer $wv2 '/silent /install'
    }

    # 3. Tell Teams it is running in AVD
    $teamsKey = 'HKLM:\SOFTWARE\Microsoft\Teams'
    if (-not (Test-Path $teamsKey)) { New-Item -Path $teamsKey -Force | Out-Null }
    New-ItemProperty -Path $teamsKey -Name IsWVDEnvironment -PropertyType DWord -Value 1 -Force | Out-Null

    # 4. Remove classic Teams (machine-wide installer, then per-user leftovers)
    Get-InstalledMsi '^Teams Machine-Wide Installer$' | ForEach-Object {
        Invoke-Installer msiexec.exe "/x $($_.PSChildName) /qn /norestart" @(0, 1605)
    }
    Get-ChildItem "$env:SystemDrive\Users" -Directory | ForEach-Object {
        $classic = Join-Path $_.FullName 'AppData\Local\Microsoft\Teams'
        if (Test-Path "$classic\Update.exe") {
            Write-Host "Removing classic Teams from $($_.Name)"
            Remove-Item $classic -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    # 5. WebRTC Redirector (install or upgrade). 1638 = another version already present
    Invoke-Installer msiexec.exe "/i `"$webRtc`" /qn /norestart /l*v `"$LogDir\Teams-WebRTC-MSI.log`"" @(0, 1638)

    # 6. Remove the old meeting add-in so the new one installs cleanly
    Get-InstalledMsi 'Teams Meeting Add-in' | ForEach-Object {
        Invoke-Installer msiexec.exe "/x $($_.PSChildName) /qn /norestart" @(0, 1605)
    }

    # 7. New Teams (latest) plus machine-wide meeting add-in
    Invoke-Installer $bootstrapper '-p --installTMA'

    $pkg = Get-AppxProvisionedPackage -Online | Where-Object DisplayName -eq 'MSTeams'
    if (-not $pkg) { throw 'Teams is not provisioned after install' }
    Write-Host "Teams provisioned: $($pkg.Version)"

    $exit = if ($Reboot) { 3010 } else { 0 }
}
catch {
    Write-Host "ERROR: $($_.Exception.Message)"
    $exit = 1
}
finally {
    Remove-Item $WorkDir -Recurse -Force -ErrorAction SilentlyContinue
}
Stop-Transcript | Out-Null
exit $exit

# Removes new Teams, the meeting add-in and WebRTC Redirector. Close classic Outlook first.
# Note: this also deletes users' Teams cache. WebView2 is left in place.
$ErrorActionPreference = 'Stop'
$ProgressPreference    = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$LogDir = "$env:ProgramData\Microsoft\IntuneManagementExtension\Logs"
Start-Transcript -Path "$LogDir\Teams-Uninstall.log" -Append | Out-Null

try {
    $exe = "$env:SystemRoot\Temp\teamsbootstrapper.exe"
    Invoke-WebRequest 'https://go.microsoft.com/fwlink/?linkid=2243204&clcid=0x409' -OutFile $exe -UseBasicParsing
    $sig = Get-AuthenticodeSignature $exe
    if ($sig.Status -ne 'Valid' -or $sig.SignerCertificate.Subject -notmatch 'O=Microsoft Corporation') {
        throw 'Signature check failed'
    }
    $p = Start-Process $exe -ArgumentList '-x' -Wait -PassThru
    if ($p.ExitCode -ne 0) { throw "Bootstrapper failed: $($p.ExitCode)" }

    Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
                     'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*' -ErrorAction SilentlyContinue |
        Where-Object { $_.DisplayName -match 'WebRTC Redirector' -and $_.PSChildName -match '^\{.+\}$' } |
        ForEach-Object {
            $m = Start-Process msiexec.exe -ArgumentList "/x $($_.PSChildName) /qn /norestart" -Wait -PassThru
            if ($m.ExitCode -notin 0, 1605, 3010) { throw "WebRTC removal failed: $($m.ExitCode)" }
        }

    Remove-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Teams' -Name IsWVDEnvironment -ErrorAction SilentlyContinue
    Remove-Item $exe -Force
    $exit = 0
}
catch {
    Write-Host "ERROR: $($_.Exception.Message)"
    $exit = 1
}
Stop-Transcript | Out-Null
exit $exit

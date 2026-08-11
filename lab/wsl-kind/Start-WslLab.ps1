param(
    [string]$Distro = 'Ubuntu-24.04',
    [string]$KeepalivePath = '/mnt/s/projects/LinuxIR-Collector/lab/wsl-kind/keepalive.sh'
)

$ErrorActionPreference = 'Stop'
$statePath = Join-Path ([System.IO.Path]::GetTempPath()) 'linuxir-wsl-kind-keepalive.pid'

if (Test-Path -LiteralPath $statePath) {
    $existingPid = [int](Get-Content -Raw -LiteralPath $statePath)
    $existing = Get-CimInstance Win32_Process -Filter "ProcessId = $existingPid" -ErrorAction SilentlyContinue
    if ($null -ne $existing -and $existing.Name -eq 'wsl.exe' -and $existing.CommandLine -like "*$KeepalivePath*") {
        Write-Output "WSL keepalive is already running; PID=$existingPid"
        exit 0
    }
    Remove-Item -LiteralPath $statePath -Force
}

$process = Start-Process -FilePath 'wsl.exe' `
    -ArgumentList @('-d', $Distro, '--', 'sh', $KeepalivePath) `
    -WindowStyle Hidden `
    -PassThru
Set-Content -LiteralPath $statePath -Value $process.Id -Encoding ascii
Start-Sleep -Seconds 2
if ($process.HasExited) {
    Remove-Item -LiteralPath $statePath -Force
    throw "WSL keepalive failed to start; exit code $($process.ExitCode)"
}
Write-Output "WSL keepalive started; PID=$($process.Id); distro=$Distro"

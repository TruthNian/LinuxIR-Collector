param(
    [string]$KeepalivePath = '/mnt/s/projects/LinuxIR-Collector/lab/wsl-kind/keepalive.sh'
)

$ErrorActionPreference = 'Stop'
$statePath = Join-Path ([System.IO.Path]::GetTempPath()) 'linuxir-wsl-kind-keepalive.pid'
if (-not (Test-Path -LiteralPath $statePath)) {
    Write-Output 'WSL keepalive is not running.'
    exit 0
}

$keepalivePid = [int](Get-Content -Raw -LiteralPath $statePath)
$process = Get-CimInstance Win32_Process -Filter "ProcessId = $keepalivePid" -ErrorAction SilentlyContinue
if ($null -eq $process) {
    Remove-Item -LiteralPath $statePath -Force
    Write-Output 'The keepalive process already exited; removed the stale state file.'
    exit 0
}
if ($process.Name -ne 'wsl.exe' -or $process.CommandLine -notlike "*$KeepalivePath*") {
    throw "PID $keepalivePid belongs to another process; refusing to stop it."
}

Stop-Process -Id $keepalivePid
Remove-Item -LiteralPath $statePath -Force
Write-Output "WSL keepalive stopped; PID=$keepalivePid"

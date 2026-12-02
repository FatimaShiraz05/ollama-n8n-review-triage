# laptop-setup.ps1 - Windows laptop setup for local AI work (CPU only, no GPU / CUDA / flash-attn)
# Run in a normal PowerShell window (Admin not needed):
#   powershell -ExecutionPolicy Bypass -File .\setup\laptop-setup.ps1
# Click "Yes" whenever Windows shows a UAC (Yes/No) popup.
# The script never restarts the computer.

$ErrorActionPreference = 'Continue'
$Summary = New-Object System.Collections.Generic.List[object]
function Add-Result($item, $status, $why) { $Summary.Add([pscustomobject]@{ Item = $item; Status = $status; Reason = $why }) }
function Refresh-Path {
    $env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User')
}

# ---------------- 1. Specs ----------------
Write-Host "`n=== 1. Laptop specs ===" -ForegroundColor Cyan
$cpu   = Get-CimInstance Win32_Processor | Select-Object -First 1
$cs    = Get-CimInstance Win32_ComputerSystem
$os    = Get-CimInstance Win32_OperatingSystem
$gpus  = Get-CimInstance Win32_VideoController | ForEach-Object { $_.Name }
$cDrv  = Get-PSDrive C
$ramGB  = [math]::Round($cs.TotalPhysicalMemory / 1GB, 1)
$freeGB = [math]::Round($cDrv.Free / 1GB, 1)
[pscustomobject]@{
    CPU            = $cpu.Name.Trim()
    Cores          = $cpu.NumberOfCores
    Threads        = $cpu.NumberOfLogicalProcessors
    'RAM (GB)'     = $ramGB
    GPU            = ($gpus -join ', ')
    'C: free (GB)' = $freeGB
    Windows        = "$($os.Caption) $($os.Version) (build $($os.BuildNumber))"
} | Format-List

# ---------------- 2. Dev tools ----------------
Write-Host "=== 2. Dev tools (winget) ===" -ForegroundColor Cyan
if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
    Write-Host "winget not found. Update 'App Installer' from the Microsoft Store, then run again." -ForegroundColor Red
    exit 1
}
function Install-IfMissing($name, $id) {
    $null = winget list --id $id -e --accept-source-agreements 2>$null
    if ($LASTEXITCODE -eq 0) { Write-Host "$name already installed."; Add-Result $name 'Already there' '-'; return }
    Write-Host "Installing $name ... (click Yes on UAC)" -ForegroundColor Yellow
    winget install --id $id -e --silent --accept-package-agreements --accept-source-agreements
    if ($LASTEXITCODE -eq 0) { Add-Result $name 'Installed' '-' } else { Add-Result $name 'FAIL' "winget exit code $LASTEXITCODE" }
}
Install-IfMissing 'Python 3.12'  'Python.Python.3.12'
Install-IfMissing 'Git'          'Git.Git'
Install-IfMissing 'VS Code'      'Microsoft.VisualStudioCode'
Install-IfMissing 'uv'           'astral-sh.uv'
Install-IfMissing 'FFmpeg'       'Gyan.FFmpeg'
# Node.js is not installed here: start-n8n.ps1 keeps its own copy of the version n8n needs.
Add-Result 'NVIDIA driver / CUDA / flash-attn' 'Skip' 'No dedicated GPU'
Refresh-Path

# ---------------- 3. Ollama + Gemma ----------------
Write-Host "`n=== 3. Ollama + Gemma ===" -ForegroundColor Cyan
Install-IfMissing 'Ollama' 'Ollama.Ollama'
Refresh-Path
$ollama = (Get-Command ollama -ErrorAction SilentlyContinue).Source
if (-not $ollama) { $ollama = "$env:LOCALAPPDATA\Programs\Ollama\ollama.exe" }
$model = if ($ramGB -ge 16) { 'gemma3:4b' } else { 'gemma3:1b' }
Write-Host "RAM $ramGB GB -> model: $model"
if (Test-Path $ollama) {
    try { Invoke-RestMethod http://127.0.0.1:11434/api/version -TimeoutSec 3 | Out-Null }
    catch { Start-Process $ollama -ArgumentList 'serve' -WindowStyle Hidden; Start-Sleep 5 }
    & $ollama pull $model
    Write-Host "Running a test prompt..."
    & $ollama run $model "Reply in one short sentence: what is 2+2?"
    Write-Host "`n'ollama ps' (PROCESSOR should say '100% CPU'):"
    & $ollama ps
    $ps = (& $ollama ps) -join "`n"
    if ($ps -match 'CPU') { Add-Result "Gemma ($model)" 'Download + test OK' 'Running on CPU' }
    else { Add-Result "Gemma ($model)" 'Check' "CPU not shown in 'ollama ps'" }
} else {
    Add-Result "Gemma ($model)" 'FAIL' 'ollama.exe not found'
}

# ---------------- 4. Docker + WSL2 (only on bigger machines) ----------------
Write-Host "`n=== 4. Docker Desktop + WSL2 ===" -ForegroundColor Cyan
$RestartNeeded = $false
if ($ramGB -ge 16 -and $freeGB -ge 40) {
    Write-Host "RAM $ramGB GB, free $freeGB GB: installing WSL2 (UAC -> Yes)." -ForegroundColor Yellow
    $p = Start-Process wsl.exe -ArgumentList '--install', '--no-distribution' -Verb RunAs -Wait -PassThru
    if ($p.ExitCode -eq 0) { Add-Result 'WSL2' 'Installed' 'Restart needed'; $RestartNeeded = $true }
    else { Add-Result 'WSL2' 'FAIL' "exit code $($p.ExitCode)" }
    Install-IfMissing 'Docker Desktop' 'Docker.DockerDesktop'
    $RestartNeeded = $true
} else {
    $why = @()
    if ($ramGB -lt 16)  { $why += "RAM $ramGB GB (needs 16)" }
    if ($freeGB -lt 40) { $why += "only $freeGB GB free on C: (needs 40)" }
    $reason = $why -join '; '
    Write-Host "Skip: $reason" -ForegroundColor Yellow
    Add-Result 'WSL2'           'Skip' $reason
    Add-Result 'Docker Desktop' 'Skip' $reason
}

# ---------------- 5. Summary ----------------
Write-Host "`n=== 5. Summary ===" -ForegroundColor Cyan
$Summary | Format-Table -AutoSize -Wrap
if ($RestartNeeded) {
    Write-Host "Restart the laptop to finish WSL2/Docker. The script did not restart it." -ForegroundColor Magenta
}

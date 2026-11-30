# start-n8n.ps1 - installs n8n (once), imports the workflow and starts n8n.
# Run from this folder in a normal PowerShell window:
#   powershell -ExecutionPolicy Bypass -File .\start-n8n.ps1
# Leave the window open while you use n8n. Press Ctrl+C to stop it.

$ErrorActionPreference = 'Stop'
$here     = Split-Path -Parent $MyInvocation.MyCommand.Path
$workflow = Join-Path $here 'workflows\review-triage.json'
$n8nVersion = '2.49.9'

function Refresh-Path {
    $env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User')
}

# 1. Node.js 24 or newer (n8n needs it)
$nodeMajor = 0
if (Get-Command node -ErrorAction SilentlyContinue) { $nodeMajor = [int]((node -v).TrimStart('v').Split('.')[0]) }
if ($nodeMajor -lt 24) {
    Write-Host "Installing Node.js LTS (click Yes if Windows asks)..." -ForegroundColor Yellow
    winget install --id OpenJS.NodeJS.LTS -e --silent --accept-package-agreements --accept-source-agreements
    Refresh-Path
}
Write-Host "Node.js $(node -v)"

# 2. n8n (installed once, globally)
$installed = $null
if (Get-Command n8n -ErrorAction SilentlyContinue) { $installed = (n8n --version 2>$null | Select-Object -Last 1) }
if ($installed -ne $n8nVersion) {
    Write-Host "Installing n8n $n8nVersion (takes a few minutes the first time)..." -ForegroundColor Yellow
    npm install -g "n8n@$n8nVersion"
    Refresh-Path
}

# 3. Ollama must be running with the model
try { Invoke-RestMethod http://127.0.0.1:11434/api/version -TimeoutSec 3 | Out-Null }
catch {
    Write-Host "Starting Ollama..." -ForegroundColor Yellow
    Start-Process ollama -ArgumentList 'serve' -WindowStyle Hidden
    Start-Sleep 5
}
ollama pull gemma3:1b

# 4. Import + publish the workflow, then start n8n
$env:N8N_DIAGNOSTICS_ENABLED = 'false'
n8n import:workflow --input="$workflow"
n8n publish:workflow --id=rvwTriage0000001

Write-Host ""
Write-Host "n8n is starting. Open http://localhost:5678 in your browser." -ForegroundColor Green
Write-Host "Then, in a SECOND PowerShell window, run: .\test-workflow.ps1" -ForegroundColor Green
n8n start

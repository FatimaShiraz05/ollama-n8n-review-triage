# start-n8n.ps1 - installs n8n (once), imports the workflow and starts n8n.
# Run from this folder in a normal PowerShell window (Admin not needed):
#   powershell -ExecutionPolicy Bypass -File .\start-n8n.ps1
# Leave the window open while you use n8n. Press Ctrl+C to stop it.
#
# n8n 2.49.9 does not install on Node.js 26: one of its packages has no ready-made
# Windows binary for it. This script therefore keeps its own copy of Node.js 24 in
# $NodeDir and does not touch any other Node.js on the computer.
# To remove Node.js 24 and n8n again, delete that folder.

param([string]$NodeDir = (Join-Path $env:USERPROFILE '.node24'))

$ErrorActionPreference = 'Stop'
$ProgressPreference    = 'SilentlyContinue'
$here        = Split-Path -Parent $MyInvocation.MyCommand.Path
$workflow    = Join-Path $here 'workflows\review-triage.json'
$nodeVersion = 'v24.23.0'
$n8nVersion  = '2.49.9'
$n8n         = Join-Path $NodeDir 'n8n.cmd'

# 1. Private copy of Node.js 24 (official zip, checksum verified)
if (-not (Test-Path (Join-Path $NodeDir 'node.exe'))) {
    Write-Host "Downloading Node.js $nodeVersion (about 36 MB)..." -ForegroundColor Yellow
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $name = "node-$nodeVersion-win-x64"
    $base = "https://nodejs.org/dist/$nodeVersion"
    $tmp  = Join-Path $env:TEMP ("node24-" + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $tmp | Out-Null
    Invoke-WebRequest "$base/$name.zip" -OutFile "$tmp\$name.zip" -UseBasicParsing
    $sums = (Invoke-WebRequest "$base/SHASUMS256.txt" -UseBasicParsing).Content -split "`n"
    $line = $sums | Where-Object { $_.Trim().EndsWith("  $name.zip") } | Select-Object -First 1
    $hash = (Get-FileHash "$tmp\$name.zip" -Algorithm SHA256).Hash
    if (-not $line -or ($line.Trim() -split '\s+')[0] -ne $hash) { throw 'Node.js download failed the checksum test.' }
    & "$env:SystemRoot\System32\tar.exe" -xf "$tmp\$name.zip" -C $tmp
    if ($LASTEXITCODE -ne 0) { throw 'Could not unpack Node.js.' }
    Move-Item "$tmp\$name" $NodeDir
    Remove-Item $tmp -Recurse -Force
}
$env:Path = "$NodeDir;$env:Path"
Write-Host "Node.js $(node -v)"

# 2. n8n (installed once, inside $NodeDir)
$installed = $null
if (Test-Path $n8n) { $installed = (& $n8n --version | Select-Object -Last 1) }
if ($installed -ne $n8nVersion) {
    Write-Host "Installing n8n $n8nVersion. This is a big package: it took 42 minutes on an 8 GB laptop." -ForegroundColor Yellow
    & (Join-Path $NodeDir 'npm.cmd') install -g "n8n@$n8nVersion" --prefix $NodeDir --no-fund --no-audit --loglevel=error
    if ($LASTEXITCODE -ne 0) { throw 'n8n could not be installed. See the npm messages above.' }
}

# 3. Ollama must be running with the model
# (right after installing Ollama, an already open window does not have it in PATH yet)
$ollama = (Get-Command ollama -ErrorAction SilentlyContinue).Source
if (-not $ollama) { $ollama = Join-Path $env:LOCALAPPDATA 'Programs\Ollama\ollama.exe' }
if (-not (Test-Path $ollama)) { throw 'Ollama is not installed. Run setup\laptop-setup.ps1 or get it from https://ollama.com' }
try { Invoke-RestMethod http://127.0.0.1:11434/api/version -TimeoutSec 3 | Out-Null }
catch {
    Write-Host "Starting Ollama..." -ForegroundColor Yellow
    Start-Process $ollama -ArgumentList 'serve' -WindowStyle Hidden
    Start-Sleep 5
}
$ErrorActionPreference = 'Continue'   # ollama and n8n write normal progress to the error stream
& $ollama pull gemma3:1b
if ($LASTEXITCODE -ne 0) { throw 'The model gemma3:1b could not be downloaded.' }

# 4. Import + publish the workflow, then start n8n (reachable from this computer only)
$env:N8N_DIAGNOSTICS_ENABLED = 'false'
$env:N8N_LISTEN_ADDRESS      = '127.0.0.1'
& $n8n import:workflow --input="$workflow"
if ($LASTEXITCODE -ne 0) { throw 'The workflow could not be imported.' }
& $n8n publish:workflow --id=rvwTriage0000001
if ($LASTEXITCODE -ne 0) { throw 'The workflow could not be published.' }

Write-Host ""
Write-Host "n8n is starting. The first start can take about 5 minutes." -ForegroundColor Green
Write-Host "When you see 'Editor is now accessible', open http://localhost:5678" -ForegroundColor Green
Write-Host "or run .\test-workflow.ps1 in a SECOND PowerShell window." -ForegroundColor Green
& $n8n start

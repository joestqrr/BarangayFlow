<#
    Start or stop the BarangayFlow local demo.

    From the repo root:

        .\start-demo.ps1            # start the API and the web app
        .\start-demo.ps1 -Stop      # stop both
        .\start-demo.ps1 -Rebuild   # rebuild the web app first

    The API runs on http://localhost:5000 and the built Flutter web app on
    http://localhost:8080. Logs are written to backend\logs\.
#>

param(
    [switch]$Stop,
    [switch]$Rebuild
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$backend = Join-Path $root "backend"
$logDir = Join-Path $backend "logs"

function Get-PortOwner([int]$Port) {
    $conn = Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue
    if ($conn) { return $conn[0].OwningProcess }
    return $null
}

if ($Stop) {
    foreach ($port in 5000, 8080) {
        $owner = Get-PortOwner $port
        if ($owner) {
            Stop-Process -Id $owner -Force -ErrorAction SilentlyContinue
            Write-Host "stopped process $owner on port $port"
        } else {
            Write-Host "port $port already free"
        }
    }
    return
}

New-Item -ItemType Directory -Force -Path $logDir | Out-Null

if (-not (Test-Path (Join-Path $backend ".env"))) {
    throw "backend\.env is missing. Copy .env.example and fill it in first."
}

if ($Rebuild -or -not (Test-Path (Join-Path $root "build\web\index.html"))) {
    Write-Host "building the Flutter web app ..."
    Push-Location $root
    # `flutter build web` writes its wasm dry-run note to stderr; with
    # ErrorActionPreference=Stop PowerShell would treat that note as a fatal
    # error even though the build succeeded.
    $previous = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    try {
        # No --dart-define needed: a web build served from localhost resolves
        # the API to http://localhost:5000 at runtime (lib/api/api_config.dart).
        flutter build web --release
        $exit = $LASTEXITCODE
    } finally {
        $ErrorActionPreference = $previous
        Pop-Location
    }
    if ($exit -ne 0) { throw "flutter build web failed (exit $exit)" }
}

if (-not (Get-PortOwner 5000)) {
    Start-Process python `
        -ArgumentList "-m", "uvicorn", "app:app", "--host", "0.0.0.0", "--port", "5000" `
        -WorkingDirectory $backend -WindowStyle Hidden `
        -RedirectStandardOutput (Join-Path $logDir "api.out.log") `
        -RedirectStandardError (Join-Path $logDir "api.err.log")
    Write-Host "starting API on http://localhost:5000"
} else {
    Write-Host "API already running on port 5000"
}

if (-not (Get-PortOwner 8080)) {
    Start-Process python `
        -ArgumentList "-m", "uvicorn", "scripts.serve_web:app", "--host", "127.0.0.1", "--port", "8080" `
        -WorkingDirectory $backend -WindowStyle Hidden `
        -RedirectStandardOutput (Join-Path $logDir "web.out.log") `
        -RedirectStandardError (Join-Path $logDir "web.err.log")
    Write-Host "starting web app on http://localhost:8080"
} else {
    Write-Host "web app already running on port 8080"
}

$ready = $false
for ($i = 0; $i -lt 40; $i++) {
    Start-Sleep -Seconds 1
    try {
        $api = Invoke-RestMethod "http://127.0.0.1:5000/api/health" -TimeoutSec 2
        $web = Invoke-WebRequest "http://127.0.0.1:8080/" -UseBasicParsing -TimeoutSec 2
        if ($api.success -and $web.StatusCode -eq 200) { $ready = $true; break }
    } catch { }
}

if (-not $ready) {
    Write-Host "Something did not start. Check backend\logs\api.err.log and web.err.log."
    exit 1
}

Write-Host ""
Write-Host "Ready: http://localhost:8080"
Write-Host "OTPs:  backend\logs\mail.log (only when MAIL_DEV_MODE=1)"
Write-Host "Stop:  .\start-demo.ps1 -Stop"

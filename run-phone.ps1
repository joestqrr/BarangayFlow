# Runs the app on the wireless-adb phone, auto-detecting the device id
# (its port changes) and this PC's LAN IP (so the phone can reach the backend).
#
# Any extra arguments are passed straight through to `flutter run`, so:
#
#   run-phone.bat              debug build + hot reload (default, for coding)
#   run-phone.bat --release    release build (judge the splash / demo here)
#   run-phone.bat --profile    profile build
#
# Use --release to judge anything about cold-start speed. A debug build pays
# JIT and shader compilation on the first frame, which can hold the OS launch
# screen up for a second or more before the splash is even visible — the
# artwork itself is identical in both.
param(
    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]] $FlutterArgs = @()
)

$ErrorActionPreference = 'Stop'

# 1. Find the wireless adb device: the ip:port entry reported by adb.
$dev = (adb devices |
        Select-String -Pattern '(\d+\.\d+\.\d+\.\d+:\d+)\s+device' |
        ForEach-Object { $_.Matches[0].Groups[1].Value }) |
        Select-Object -First 1

if (-not $dev) {
    Write-Host 'No wireless adb device found.' -ForegroundColor Red
    Write-Host 'Connect first, e.g.   adb connect <phone-ip>:<port>'
    exit 1
}

# 2. Find this PC's LAN IPv4, preferring the real Wi-Fi/Ethernet adapter.
$ip = (Get-NetIPAddress -AddressFamily IPv4 |
       Where-Object { $_.IPAddress -notmatch '^(127\.|169\.254\.)' -and $_.PrefixOrigin -ne 'WellKnown' } |
       Sort-Object { $_.InterfaceAlias -notmatch 'Wi-Fi|Ethernet' } |
       Select-Object -First 1).IPAddress

if (-not $ip) { $ip = '127.0.0.1' }

Write-Host "Device : $dev"
Write-Host "Server : http://${ip}:5000"
if ($FlutterArgs) { Write-Host "Mode   : $($FlutterArgs -join ' ')" } else { Write-Host 'Mode   : debug (hot reload)' }
Write-Host ''

flutter run -d $dev --dart-define=API_BASE_URL="http://${ip}:5000" @FlutterArgs

$ErrorActionPreference = 'Stop'
$adb = 'C:\Android\platform-tools\adb.exe'
$emulator = 'C:\Android\emulator\emulator.exe'

& $adb start-server | Out-Null
$connected = & $adb devices | Select-String 'emulator-\d+\s+device'

if (-not $connected) {
  Get-Process -Name 'emulator' -ErrorAction SilentlyContinue |
    Stop-Process -Force -ErrorAction SilentlyContinue
  Start-Sleep -Seconds 2
  Start-Process -FilePath $emulator -ArgumentList @(
    '-avd', 'Pixel_API_35',
    '-no-snapshot',
    '-gpu', 'swiftshader_indirect'
  )
}

$deadline = (Get-Date).AddMinutes(2)
do {
  Start-Sleep -Seconds 2
  $connected = & $adb devices | Select-String 'emulator-\d+\s+device'
} while (-not $connected -and (Get-Date) -lt $deadline)

if (-not $connected) {
  Write-Error 'O Pixel API 35 não ficou disponível no ADB.'
  exit 1
}

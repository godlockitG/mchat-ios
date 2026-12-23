param(
    [string]$Ipa = "",
    [switch]$SetupOnly
)
# Установка MChat.ipa с Windows-ПК через Sideloadly (бесплатный Apple ID).
# Требуется: Apple Devices (Apple Mobile Device Service) + Sideloadly + подключённый iPhone (доверять компьютеру).
$ErrorActionPreference = "Stop"
[Console]::OutputEncoding = [Text.Encoding]::UTF8

if (-not $Ipa) {
    $root = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
    $Ipa = Join-Path $root "dist\MChat.ipa"
}

Write-Host "=== MChat: установка на iPhone с Windows ===" -ForegroundColor Cyan

# 1. Apple Mobile Device Service (usbmuxd) — без него Windows не видит iPhone.
$svc = Get-Service -Name "Apple Mobile Device Service" -ErrorAction SilentlyContinue
$appleOk = ($svc -and $svc.Status -eq "Running") -or [bool](Get-Process -Name "AppleMobileDeviceProcess" -ErrorAction SilentlyContinue)
if ($svc) {
    Write-Host "[ok] Apple Mobile Device Service: $($svc.Status)"
} elseif ($appleOk) {
    Write-Host "[ok] Apple Devices запущен (AppleMobileDeviceProcess)"
} else {
    Write-Host "[!] Apple Devices / Apple Mobile Device Service не запущен." -ForegroundColor Yellow
    Write-Host "    Установите/откройте Apple Devices из Microsoft Store (или iTunes для Windows)."
}

# 2. Sideloadly
$sideloadly = @(
    "${env:ProgramFiles}\Sideloadly\Sideloadly.exe",
    "${env:ProgramFiles(x86)}\Sideloadly\Sideloadly.exe",
    "$env:LOCALAPPDATA\Sideloadly\sideloadly.exe",
    "$env:LOCALAPPDATA\Programs\Sideloadly\Sideloadly.exe"
) | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $sideloadly) {
    Write-Host "[!] Sideloadly не найден." -ForegroundColor Yellow
    Write-Host "    Скачайте с https://sideloadly.io и установите (нужны права администратора)."
}

# 3. IPA
$ipaOk = Test-Path $Ipa
if ($ipaOk) {
    $size = [math]::Round((Get-Item $Ipa).Length / 1MB, 1)
    Write-Host "[ok] IPA: $Ipa ($size МБ)"
} else {
    Write-Host "[!] Нет файла IPA: $Ipa" -ForegroundColor Yellow
    Write-Host "    Соберите его: GitHub Actions (workflow «iOS build (IPA)», job test-and-unsigned →"
    Write-Host "    artifact MChat-unsigned-ipa → распаковать и положить в dist\MChat.ipa), либо на Mac:"
    Write-Host "    xcodegen generate && xcodebuild -project MChat.xcodeproj -scheme MChat -configuration Release -sdk iphoneos -derivedDataPath build CODE_SIGNING_ALLOWED=NO build"
    Write-Host "    (см. INSTALL-WINDOWS.md)."
}

if (-not $sideloadly -or -not $ipaOk -or -not $appleOk) {
    if ($sideloadly) { Start-Process explorer.exe -ArgumentList "/select,`"$sideloadly`"" }
    if (-not $appleOk) { Start-Process "ms-windows-store://search/?query=Apple%20Devices" }
    Write-Host ""
    Write-Host "Порядок действий после установки недостающих компонентов:" -ForegroundColor Cyan
    Write-Host "  1) Apple Devices: установить и открыть один раз (драйверы)."
    Write-Host "  2) Sideloadly: установить, подключить iPhone кабелем, нажать «Доверять этому компьютеру»."
    Write-Host "  3) Перезапустить этот скрипт: scripts\install-ios-windows.ps1 -Ipa dist\MChat.ipa"
    if ($SetupOnly) { exit 0 }
    exit 2
}

Write-Host ""
Write-Host "В открывшемся Sideloadly:" -ForegroundColor Cyan
Write-Host "  • IPA File: $Ipa"
Write-Host "  • Apple account: ваши Apple ID (бесплатного достаточно)"
Write-Host "  • нажать Start; ввести пароль Apple ID и код 2FA в самом Sideloadly;"
Write-Host "  • на iPhone: Настройки → Основные → VPN и управление устройством → доверять разработчику."
Write-Host "  Подпись бесплатным Apple ID живёт 7 дней; приложение на устройстве ограничено 3 приложениями."
Write-Host "  Сертификат/пароль в скрипт не передаются и не сохраняются." -ForegroundColor DarkGray
Start-Process -FilePath $sideloadly -ArgumentList "`"$Ipa`""

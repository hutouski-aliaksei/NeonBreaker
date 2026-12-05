# Сборка Neon Breaker для Android: build/android/NeonBreaker.apk (отладочная подпись — для установки на свой телефон).
# Нужны: шаблоны экспорта Godot 4.7.2, JDK 17 и Android SDK (platform-tools, build-tools),
# пути к ним и отладочное хранилище ключей — в настройках редактора Godot (см. README, «Сборка для Android»).
#
# Запуск из папки проекта:  powershell -ExecutionPolicy Bypass -File tools\build_android.ps1
# Установка на телефон (включена отладка по USB):  powershell -ExecutionPolicy Bypass -File tools\build_android.ps1 -Install
param(
    [string]$Godot = "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64_console.exe",
    [string]$Sdk = "$env:LOCALAPPDATA\Android\Sdk",
    [switch]$Install
)
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$out = Join-Path $root "build\android"
New-Item -ItemType Directory -Force $out | Out-Null
$apk = Join-Path $out "NeonBreaker.apk"

$version = (Select-String -Path (Join-Path $root "project.godot") -Pattern '^config/version="(.+)"').Matches[0].Groups[1].Value
Write-Host "Neon Breaker $version — сборка для Android"

& $Godot --headless --path $root --export-debug "Android" $apk
if ($LASTEXITCODE -ne 0 -or -not (Test-Path $apk)) {
    throw "Экспорт не удался (код $LASTEXITCODE)"
}
$size = (Get-Item $apk).Length / 1MB
Write-Host ("Готово: {0} ({1:N1} МБ)" -f $apk, $size)

if ($Install) {
    $adb = Join-Path $Sdk "platform-tools\adb.exe"
    & $adb install -r $apk
    & $adb shell monkey -p org.neonbreaker.game -c android.intent.category.LAUNCHER 1 | Out-Null
}

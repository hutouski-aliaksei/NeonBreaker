# Сборка Neon Breaker для Windows: build/windows/NeonBreaker.exe (один файл, ресурсы внутри)
# и архив build/NeonBreaker-<версия>-windows.zip для раздачи.
# Нужны шаблоны экспорта Godot той же версии (%APPDATA%\Godot\export_templates\4.7.2.stable).
#
# Запуск из папки проекта:  powershell -ExecutionPolicy Bypass -File tools\build_windows.ps1
param(
    [string]$Godot = "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64_console.exe"
)
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$out = Join-Path $root "build\windows"
New-Item -ItemType Directory -Force $out | Out-Null

$version = (Select-String -Path (Join-Path $root "project.godot") -Pattern '^config/version="(.+)"').Matches[0].Groups[1].Value
Write-Host "Neon Breaker $version — сборка для Windows"

& $Godot --headless --path $root --export-release "Windows Desktop" (Join-Path $out "NeonBreaker.exe")
if ($LASTEXITCODE -ne 0 -or -not (Test-Path (Join-Path $out "NeonBreaker.exe"))) {
    throw "Экспорт не удался (код $LASTEXITCODE)"
}

$zip = Join-Path $root "build\NeonBreaker-$version-windows.zip"
if (Test-Path $zip) { Remove-Item $zip }
Compress-Archive -Path (Join-Path $out "*") -DestinationPath $zip
$exe = Get-Item (Join-Path $out "NeonBreaker.exe")
Write-Host ("Готово: {0} ({1:N1} МБ), архив {2}" -f $exe.FullName, ($exe.Length / 1MB), $zip)

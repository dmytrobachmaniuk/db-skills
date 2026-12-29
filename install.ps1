# Підключає Install-ClaudeKit (ckit) у PowerShell-профіль. Запуск: .\install.ps1
$script = Join-Path $PSScriptRoot 'Install-ClaudeKit.ps1'
$line = ". `"$script`""

New-Item -ItemType Directory -Force (Split-Path $PROFILE) | Out-Null
if ((Test-Path $PROFILE) -and (Select-String -Path $PROFILE -SimpleMatch $line -Quiet)) {
    Write-Host "Уже підключено в $PROFILE" -ForegroundColor Green
} else {
    Add-Content $PROFILE $line
    Write-Host "Додано в $PROFILE" -ForegroundColor Green
}
. $script
Write-Host "Готово: команда ckit доступна (у інших відкритих вікнах — після . `$PROFILE)."

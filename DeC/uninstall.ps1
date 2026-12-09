# Removes what install.ps1 created: the desktop shortcut, the uninstall entry and the
# program folder. Your own data (%APPDATA%\udec: identity, journals, theme) is left alone.

$ErrorActionPreference = 'SilentlyContinue'

$reg = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\udec'
$target = (Get-ItemProperty -Path $reg -Name InstallLocation).InstallLocation

$desktop = [Environment]::GetFolderPath('Desktop')
Remove-Item (Join-Path $desktop 'udec.lnk') -Force

Add-Type -AssemblyName System.Windows.Forms
$where = if ($target) { $target } else { 'папку установки' }
$answer = [System.Windows.Forms.MessageBox]::Show(
    "Удалить udec из $where?`n`nДанные (%APPDATA%\udec) останутся на месте.",
    'удаление udec', 'YesNo', 'Question')
if ($answer -ne 'Yes') { Write-Host 'удаление отменено'; exit 0 }

if ($target -and (Test-Path $target)) { Remove-Item $target -Recurse -Force }
Remove-Item $reg -Recurse -Force

Write-Host 'удалено. данные: %APPDATA%\udec (можно удалить руками).'
Start-Sleep -Seconds 2

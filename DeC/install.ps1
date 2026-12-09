# Installs udec: copies the program into a folder you choose (C:\DeC by default), puts a
# shortcut with the DeC logo on the desktop, and registers an ordinary "uninstall a program"
# entry. Nothing else is required on the machine: the program is self-contained, and the
# catalog (Supabase) is reached over https, so there is no database to install locally.
#
#   powershell -NoProfile -ExecutionPolicy Bypass -File install.ps1
#   powershell -NoProfile -ExecutionPolicy Bypass -File install.ps1 "D:\udec"
#
# Without arguments a folder picker opens with C:\DeC already selected.

$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $MyInvocation.MyCommand.Path

# The payload is the published, self-contained program. It normally sits in .\bin next to this
# script; the fallbacks let the same script run when only the launcher was copied to the
# desktop, or when the build is still in the publish folder of the repository.
$candidates = @(
    (Join-Path $root 'bin'),
    (Join-Path $env:USERPROFILE 'Desktop\DeC\bin'),
    'E:\qwen DeC\publish\rel2'
)
$payload = $null
foreach ($candidate in $candidates) {
    if (Test-Path (Join-Path $candidate 'udec.exe')) { $payload = $candidate; break }
    if (Test-Path (Join-Path $candidate 'Udec.App.exe')) { $payload = $candidate; break }
}
if (-not $payload) {
    Write-Host 'не нашёл собранные файлы программы (bin\udec.exe).'
    Write-Host 'проверь, что рядом с установщиком лежит папка bin, или собери:'
    Write-Host '  dotnet publish "src\Udec.App\Udec.App.csproj" -c Release -f net10.0 -r win-x64 --self-contained true -o publish\rel2'
    exit 1
}

# Where to install: the argument wins, otherwise the folder picker with C:\DeC selected,
# otherwise C:\DeC itself when there is nobody to ask (a session without a desktop).
$default = 'C:\DeC'
$target = $default
if ($args.Count -ge 1 -and $args[0]) {
    $target = $args[0]
}
elseif ($env:SESSIONNAME -or $true) {
    try {
        Add-Type -AssemblyName System.Windows.Forms
        $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
        $dlg.Description = 'Куда установить udec (папка создастся, если её нет)'
        $dlg.ShowNewFolderButton = $true
        $dlg.SelectedPath = $default
        if ($dlg.ShowDialog() -ne 'OK') { Write-Host 'установка отменена'; exit 0 }
        $target = $dlg.SelectedPath
    }
    catch {
        $target = $default
    }
}
$target = $target.TrimEnd('\')

if ($target -ieq $payload) {
    Write-Host "нельзя устанавливать в ту же папку, откуда копируем: $target"
    exit 1
}

Write-Host "беру программу из: $payload"
Write-Host "устанавливаю в:   $target"

New-Item -ItemType Directory -Force -Path $target | Out-Null
Copy-Item -Path (Join-Path $payload '*') -Destination $target -Recurse -Force

# catalog.json is the address of the catalog; it is shipped next to the installer so that a
# new machine points at the same Supabase project without typing anything.
foreach ($name in @('uninstall.ps1', 'catalog.json', 'КАК ЗАПУСТИТЬ.txt')) {
    foreach ($sourceDir in @($root, (Join-Path $env:USERPROFILE 'Desktop\DeC'))) {
        $source = Join-Path $sourceDir $name
        if (Test-Path $source) { Copy-Item $source (Join-Path $target $name) -Force; break }
    }
}
if (-not (Test-Path (Join-Path $target 'catalog.json'))) {
    $catalog = '{' + '"dsn": "https://haytefbgvwavjsjafcob.supabase.co/rest/v1"' + '}'
    [System.IO.File]::WriteAllText((Join-Path $target 'catalog.json'), $catalog)
}

$exe = 'udec.exe'
if (-not (Test-Path (Join-Path $target $exe))) { $exe = 'Udec.App.exe' }
$exePath = Join-Path $target $exe
if (-not (Test-Path $exePath)) { Write-Host "после копирования нет исполняемого файла: $exePath"; exit 1 }

$icon = Join-Path $target 'app.ico'
if (-not (Test-Path $icon)) { $icon = $exePath }

$desktop = [Environment]::GetFolderPath('Desktop')
$shell = New-Object -ComObject WScript.Shell
$lnk = $shell.CreateShortcut((Join-Path $desktop 'udec.lnk'))
$lnk.TargetPath = $exePath
$lnk.WorkingDirectory = $target
$lnk.IconLocation = "$icon,0"
$lnk.Description = 'udec — p2p мессенджер'
$lnk.Save()
Write-Host "ярлык на рабочем столе: $desktop\udec.lnk"

$reg = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\udec'
New-Item -Force -Path $reg | Out-Null
Set-ItemProperty -Path $reg -Name DisplayName -Value 'udec (p2p мессенджер)'
Set-ItemProperty -Path $reg -Name DisplayIcon -Value $icon
Set-ItemProperty -Path $reg -Name InstallLocation -Value $target
Set-ItemProperty -Path $reg -Name DisplayVersion -Value '1.0.0'
Set-ItemProperty -Path $reg -Name Publisher -Value 'udec'
Set-ItemProperty -Path $reg -Name UninstallString -Value `
    "powershell -NoProfile -ExecutionPolicy Bypass -File `"$target\uninstall.ps1`""

Write-Host ''
Write-Host 'готово. запуск: ярлык "udec" на рабочем столе.'

if ($args.Count -lt 1 -or $args[0] -ne '--no-run') {
    try {
        Start-Process -FilePath $exePath -WorkingDirectory $target | Out-Null
        Write-Host 'программа запущена.'
    }
    catch {
        Write-Host 'не удалось запустить автоматически, запусти ярлыком.'
    }
}


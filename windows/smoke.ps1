# Runs the released files the way a user would. Used by GitHub Actions, not on a personal PC.
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
$setup = 'out/DeskKitty-Windows-Setup.exe'
$exe = "$env:LOCALAPPDATA\Programs\DeskKitty\DeskKitty.exe"
if (Test-Path $setup) {
    $p = Start-Process $setup -ArgumentList '/VERYSILENT', '/SUPPRESSMSGBOXES' -PassThru -Wait
    if ($p.ExitCode) { throw "setup exit $($p.ExitCode)" }
} else { $exe = Resolve-Path out/app/DeskKitty.exe }
$app = Start-Process $exe -PassThru
Start-Sleep 12
if ($app.HasExited) { throw "app exited with $($app.ExitCode)" }
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
$b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
$image = New-Object System.Drawing.Bitmap $b.Width, $b.Height
$g = [System.Drawing.Graphics]::FromImage($image)
$g.CopyFromScreen(0, 0, 0, 0, $image.Size)
$image.Save((Join-Path (Resolve-Path out) 'installed.png'))
$app.Refresh()
Write-Host "memory $([int]($app.WorkingSet64 / 1MB)) MB, CPU $($app.TotalProcessorTime.TotalSeconds) s"
$data = "$env:LOCALAPPDATA\DeskKitty"
if (Test-Path "$data\error.log") { Get-Content "$data\error.log"; throw 'the app logged an error' }
if (-not (Get-Content "$data\settings.json" -Raw).Contains('"Welcomed": true')) { throw 'settings were not saved' }
$second = Start-Process $exe -PassThru -Wait
if ($second.ExitCode) { throw 'second start failed' }
Start-Sleep 2
if ($app.HasExited) { throw 'second start closed the app' }
if (Test-Path $setup) {
    # Installing again and uninstalling must close the running copy first.
    Start-Process $setup -ArgumentList '/VERYSILENT', '/SUPPRESSMSGBOXES' -Wait
    if (-not $app.WaitForExit(5000)) { throw 'update did not close the app' }
    $app = Start-Process $exe -PassThru
    Start-Sleep 5
    Start-Process "$env:LOCALAPPDATA\Programs\DeskKitty\unins000.exe" -ArgumentList '/VERYSILENT' -Wait
    Start-Sleep 3
    if (-not $app.HasExited) { throw 'uninstall did not close the app' }
    if (Test-Path $exe) { throw 'uninstall left the app' }
} else { Start-Process $exe -ArgumentList '--quit' -Wait; if (-not $app.WaitForExit(5000)) { throw 'did not quit' } }
Write-Host 'PASS install, start, second start, update and uninstall'

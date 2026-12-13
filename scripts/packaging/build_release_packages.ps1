param(
    [string]$Version = "beta_3",
    [string]$GodotExe = "L:\Applications\Godot\Godot_v4.7.2-stable_win64_console.exe"
)

$ErrorActionPreference = "Stop"
$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
$ExportDir = Join-Path $RepoRoot "export"
$DistDir = Join-Path $RepoRoot "dist"
$StageDir = Join-Path $DistDir "_installer_stage"

Write-Host "=== 1. Checking release GDExtension DLL ==="
$ReleaseDll = Join-Path $RepoRoot "bin\libmathmatic.windows.template_release.x86_64.dll"
if (-not (Test-Path $ReleaseDll)) {
    throw "Missing $ReleaseDll! Build with: python -m SCons platform=windows target=template_release debug_symbols=no -j8"
}

Write-Host "=== 2. Cleaning export/ and dist/ ==="
if (Test-Path $ExportDir) { Remove-Item -Recurse -Force $ExportDir }
New-Item -ItemType Directory -Path $ExportDir -Force | Out-Null
New-Item -ItemType Directory -Path $DistDir -Force | Out-Null

Write-Host "=== 3. Exporting Windows Desktop release via Godot ==="
$ExportExe = Join-Path $ExportDir "Math-Matic.exe"
& $GodotExe --headless --path $RepoRoot --export-release "Windows Desktop" $ExportExe
if ($LASTEXITCODE -ne 0 -or -not (Test-Path $ExportExe)) {
    throw "Godot Windows Desktop release export failed (exit $LASTEXITCODE)."
}

# Verify the release GDExtension DLL was bundled alongside Math-Matic.exe
$ExportedDll = Join-Path $ExportDir "libmathmatic.windows.template_release.x86_64.dll"
if (-not (Test-Path $ExportedDll)) {
    Copy-Item -LiteralPath $ReleaseDll -Destination $ExportedDll -Force
}

# Add a crisp README for playtesters inside the zip
$ReadmeText = @"
Math-Matic ($Version) - The Cozy Number Factory
================================================
How to Play:
1. Extract this entire folder somewhere (keep Math-Matic.exe and the .dll file together).
2. Double-click Math-Matic.exe to launch!

Quick Controls:
- WASD / Middle-Mouse Drag : Pan camera
- Mouse Wheel              : Zoom in / out
- Left-Click machine       : Inspect / configure
- Left-Click Drag          : Multi-select machines & belts (Copy / Cut / Delete / Save Blueprint)
- Shift + Left-Drag (or F) : Draw Belt   |  X : Belt Overpass  |  Q/E : Rotate Belt
- Right-Click / Right-Drag : Instant Delete (or cancel active tool)
- R                        : Rotate machine or entire blueprint
- T                        : Open Upgrades   |  G : Field Guide   |  B : Blueprints
- Space / 1-4              : Pause & Speed (0x / 1x / 2x / 4x)
- Ctrl+C / Ctrl+X / Ctrl+V : Copy, Cut & Paste multi-entity blueprints
- Ctrl+B / Ctrl+S          : Save Blueprint / Quick Save

Saves are stored locally in: %APPDATA%\Godot\app_userdata\Math-matic\saves\
"@
Set-Content -Path (Join-Path $ExportDir "README.txt") -Value $ReadmeText -Encoding UTF8

Write-Host "=== 4. Building portable ZIP ==="
$ZipName = "Math-Matic-$Version-Windows-x64.zip"
$ZipPath = Join-Path $DistDir $ZipName
if (Test-Path $ZipPath) { Remove-Item -Force $ZipPath }
Compress-Archive -Path (Join-Path $ExportDir "*") -DestinationPath $ZipPath -CompressionLevel Optimal

Write-Host "=== 5. Building self-contained native Windows Setup.exe via csc.exe ==="
$SetupExe = Join-Path $DistDir "Math-Matic-$Version-Setup.exe"
if (Test-Path $SetupExe) { Remove-Item -Force $SetupExe }

$CscExe = "C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
if (-not (Test-Path $CscExe)) {
    throw "Missing $CscExe (.NET Framework 4 compiler)."
}

$SetupCs = Join-Path $PSScriptRoot "MathMaticSetup.cs"
& $CscExe /nologo /target:winexe /optimize+ /platform:anycpu `
    /r:System.Windows.Forms.dll /r:System.Drawing.dll /r:System.IO.Compression.dll /r:System.IO.Compression.FileSystem.dll `
    "/resource:$ZipPath,MathMatic.payload.zip" `
    "/out:$SetupExe" `
    $SetupCs
if ($LASTEXITCODE -ne 0 -or -not (Test-Path $SetupExe)) {
    throw "csc.exe failed to build $SetupExe (exit $LASTEXITCODE)."
}

Write-Host "=== DONE! Release artifacts ready ==="
Get-ChildItem $DistDir | Select-Object Name, @{Name="SizeMB";Expression={[math]::Round($_.Length / 1MB, 2)}} | Format-Table -AutoSize

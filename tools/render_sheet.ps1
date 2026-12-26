param(
    [Parameter(Mandatory = $true)]
    [string]$Scene,
    [string]$Out = 'records/contact.png',
    [int]$Fps = 30,
    [double]$Duration = 2.0,
    [int]$Frames = 12,
    [string]$Times = '',
    [int]$Zoom = 2,
    [int]$Cols = 4,
    [string]$Crop = '',
    [int]$Warmup = 2,
    [int]$TriggerFrame = -1,
    [string]$TriggerMethod = '',
    [switch]$DumpFrames,
    [string]$GodotPath = 'E:\Antigrivaty\Godot\Godot_v4.8-stable_win64_console.exe'
)

$ErrorActionPreference = 'Continue'
$ProjectRoot = Split-Path -Parent $PSScriptRoot

if (-not (Test-Path -LiteralPath $GodotPath)) {
    Write-Host "RENDER_SHEET FAILED: Godot executable not found: $GodotPath" -ForegroundColor Red
    exit 1
}

$userArgs = @(
    '--scene', $Scene,
    '--out', $Out,
    '--fps', $Fps.ToString(),
    '--duration', $Duration.ToString([System.Globalization.CultureInfo]::InvariantCulture),
    '--frames', $Frames.ToString(),
    '--zoom', $Zoom.ToString(),
    '--cols', $Cols.ToString(),
    '--warmup', $Warmup.ToString(),
    '--trigger-frame', $TriggerFrame.ToString()
)
if ($Times.Length -gt 0) {
    $userArgs += @('--times', $Times)
}
if ($Crop.Length -gt 0) {
    $userArgs += @('--crop', $Crop)
}
if ($TriggerMethod.Length -gt 0) {
    $userArgs += @('--trigger-method', $TriggerMethod)
}
if ($DumpFrames) {
    $userArgs += '--dump-frames'
}

$godotArgs = @(
    '--path', $ProjectRoot,
    '--fixed-fps', $Fps.ToString(),
    '--script', 'res://tools/capture_contact_sheet.gd',
    '--'
) + $userArgs

Write-Host "=== Rendering contact sheet: $Scene -> $Out ==="
$output = & $GodotPath @godotArgs 2>&1
$exitCode = $LASTEXITCODE
$hasScriptError = $false
foreach ($item in $output) {
    $line = $item.ToString()
    if ($line.Trim().Length -gt 0) {
        Write-Host "  $line"
    }
    if ($line -match '\b(ERROR:|SCRIPT ERROR:|Parse Error)') {
        $hasScriptError = $true
    }
}

if ($exitCode -ne 0) {
    Write-Host "RENDER_SHEET FAILED: exit code $exitCode" -ForegroundColor Red
    exit 1
}
if ($hasScriptError) {
    Write-Host "RENDER_SHEET FAILED: Godot reported script/engine errors during capture." -ForegroundColor Red
    exit 1
}

$absOut = $Out
if (-not [System.IO.Path]::IsPathRooted($Out)) {
    $absOut = Join-Path $ProjectRoot $Out
}
if (-not (Test-Path -LiteralPath $absOut)) {
    Write-Host "RENDER_SHEET FAILED: output file missing: $absOut" -ForegroundColor Red
    exit 1
}

Write-Host "RENDER_SHEET PASSED: $absOut" -ForegroundColor Green
exit 0

param(
    [string]$GodotPath = 'E:\Antigrivaty\Godot\Godot_v4.8-stable_win64_console.exe',
    [switch]$Vulkan,
    [int]$VulkanFrames = 140,
    [switch]$StrictLint
)

$ErrorActionPreference = 'Continue'
$ProjectRoot = Split-Path -Parent $PSScriptRoot
$ErrorPattern = '\b(ERROR:|SCRIPT ERROR:|Parse Error)'

function Fail([string]$Message) {
    Write-Host "VERIFY FAILED: $Message" -ForegroundColor Red
    exit 1
}

function Invoke-GodotCheck {
    param(
        [string]$Label,
        [string[]]$GodotArgs
    )
    Write-Host "--- $Label ---"
    $output = & $GodotPath @GodotArgs 2>&1
    $exitCode = $LASTEXITCODE
    $textLines = @()
    foreach ($item in $output) {
        $line = $item.ToString()
        $textLines += $line
        if ($line.Trim().Length -gt 0) {
            Write-Host "  $line"
        }
    }
    if ($exitCode -ne 0) {
        Fail "$Label exited with code $exitCode"
    }
    foreach ($line in $textLines) {
        if ($line -match $ErrorPattern) {
            Fail "$Label reported error: $line"
        }
    }
}

if (-not (Test-Path -LiteralPath $GodotPath)) {
    Fail "Godot executable not found: $GodotPath"
}

Write-Host "=== 1. Static Path Checks ==="
$excludedRegex = '\\\.(git|godot|agents)(\\|$)|\\(tools|docs|records)(\\|$)'
$codeFiles = Get-ChildItem -Path $ProjectRoot -Recurse -File | Where-Object {
    $_.FullName -notmatch $excludedRegex -and $_.Extension -in @('.gd', '.tscn', '.godot', '.gdshader', '.gdshaderinc')
}

$staleHits = $codeFiles | Select-String -Pattern 'res://(vfx|autoload|great_fireball)/'
if ($staleHits) {
    foreach ($hit in $staleHits) { Write-Host "  STALE: $($hit.Path):$($hit.LineNumber): $($hit.Line)" }
    Fail 'Found stale res://vfx/, res://autoload/, or res://great_fireball/ references.'
}
Write-Host '  OK: Zero stale res://vfx/, res://autoload/, or res://great_fireball/ references.'

$domainDirs = Get-ChildItem -Path $ProjectRoot -Directory | Where-Object {
    $_.Name -notin @('.git', '.godot', '.agents', 'common', 'tools', 'docs')
}
foreach ($domain in $domainDirs) {
    $domainPattern = 'res://' + [regex]::Escape($domain.Name) + '/'
    $directGdFiles = Get-ChildItem -Path $domain.FullName -File -Filter '*.gd'
    if ($directGdFiles) {
        $directHits = $directGdFiles | Select-String -Pattern $domainPattern
        if ($directHits) {
            foreach ($hit in $directHits) { Write-Host "  HARDCODED: $($hit.Path):$($hit.LineNumber): $($hit.Line)" }
            Fail "Found hardcoded self path ($domainPattern) in $($domain.Name)/*.gd; use relative './' instead."
        }
    }
    $sliceDirs = Get-ChildItem -Path $domain.FullName -Directory
    foreach ($slice in $sliceDirs) {
        $slicePattern = 'res://' + [regex]::Escape($domain.Name) + '/' + [regex]::Escape($slice.Name) + '/'
        $sliceGdFiles = Get-ChildItem -Path $slice.FullName -Recurse -File -Filter '*.gd'
        if ($sliceGdFiles) {
            $absHits = $sliceGdFiles | Select-String -Pattern $slicePattern
            if ($absHits) {
                foreach ($hit in $absHits) { Write-Host "  HARDCODED: $($hit.Path):$($hit.LineNumber): $($hit.Line)" }
                Fail "Found hardcoded self path ($slicePattern) in $($domain.Name)/$($slice.Name)/*.gd; use relative './' instead."
            }
        }
    }
}
Write-Host '  OK: Zero hardcoded self paths in vertical-slice .gd scripts.'

Write-Host "=== 2. Godot Headless Import Check ==="
Invoke-GodotCheck -Label 'godot --headless --import' -GodotArgs @('--headless', '--path', $ProjectRoot, '--import')

Write-Host "=== 3. Godot Headless Scene Load Checks ==="
$sceneFiles = Get-ChildItem -Path $ProjectRoot -Recurse -File -Filter '*.tscn' | Where-Object {
    $_.FullName -notmatch $excludedRegex
} | Sort-Object FullName

if ($sceneFiles.Count -eq 0) {
    Fail 'No .tscn files found in project.'
}

$rootPrefix = $ProjectRoot.TrimEnd('\') + '\'
foreach ($sf in $sceneFiles) {
    $rel = $sf.FullName.Substring($rootPrefix.Length).Replace('\', '/')
    $resPath = 'res://' + $rel
    Invoke-GodotCheck -Label "scene $resPath" -GodotArgs @('--headless', '--path', $ProjectRoot, '--quit', $resPath)
}
Write-Host "  OK: All $($sceneFiles.Count) scenes loaded cleanly."

Write-Host "=== 3.5. VFX Static & Scene Lint ==="
$lintArgs = @('--headless', '--path', $ProjectRoot, '--script', 'res://tools/vfx_lint.gd')
if ($StrictLint) {
    $lintArgs += @('--', '--strict')
}
Invoke-GodotCheck -Label 'vfx_lint' -GodotArgs $lintArgs

if ($Vulkan) {
    Write-Host "=== 4. Vulkan Forward+ Smoke Test ($VulkanFrames frames) ==="
    Invoke-GodotCheck -Label "vulkan --quit-after $VulkanFrames" -GodotArgs @('--path', $ProjectRoot, '--quit-after', $VulkanFrames.ToString())
}

Write-Host "VERIFY PASSED" -ForegroundColor Green
exit 0

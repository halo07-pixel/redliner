<#
.SYNOPSIS
    Fast tiered Godot headless test runner for Redliner (PowerShell 5.1+).
.EXAMPLE
    .\tools\run_tests.ps1 -Mode smoke -Filter greatsword_pose_upgrade
    .\tools\run_tests.ps1 -Mode group -Filter greatsword
    .\tools\run_tests.ps1 -Mode full -Jobs 6
#>
param(
    [ValidateSet("smoke", "group", "full")]
    [string]$Mode = "smoke",
    [string]$Filter = "",
    [int]$Jobs = 6,
    [string]$Godot = "D:\Godot_v4.7.2-stable_win64_console.exe",
    [switch]$SkipCompile,
    [switch]$ImportAssets,
    [switch]$CheckAudio
)

$ErrorActionPreference = "Stop"

if (-not (Test-Path $Godot)) {
    $cmd = Get-Command godot -ErrorAction SilentlyContinue
    if ($cmd) {
        $Godot = $cmd.Source
    } else {
        Write-Error "Godot console binary not found at '$Godot' or in PATH."
        exit 1
    }
}

$swTotal = [System.Diagnostics.Stopwatch]::StartNew()

if ($ImportAssets) {
    Write-Host "[0/3] Importing assets (--import)..." -ForegroundColor Cyan
    & $Godot --headless --path . --import | Out-Null
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}

if (-not $SkipCompile) {
    Write-Host "[1/3] Checking script compilation..." -ForegroundColor Cyan
    $compileOut = & $Godot --headless --path . --script .agents/skills/godot-gdscript/assets/check_scripts_compile.gd 2>&1
    $compileExit = $LASTEXITCODE
    $compileOut | ForEach-Object { Write-Host $_ }
    if ($compileExit -ne 0) {
        Write-Host "Compile check failed." -ForegroundColor Red
        exit $compileExit
    }
}

if ($CheckAudio -or $Mode -eq "full") {
    Write-Host "[2/3] Checking audio buses..." -ForegroundColor Cyan
    $audioOut = & $Godot --headless --path . --script .agents/skills/godot-audio/assets/check_audio_buses.gd 2>&1
    $audioExit = $LASTEXITCODE
    $audioOut | ForEach-Object { Write-Host $_ }
    if ($audioExit -ne 0) {
        Write-Host "Audio bus check failed." -ForegroundColor Red
        exit $audioExit
    }
}

$allTests = Get-ChildItem -Path "tests" -Filter "*_test.gd" | Sort-Object Name
if ($Mode -ne "full") {
    if ([string]::IsNullOrWhiteSpace($Filter)) {
        Write-Error "Mode '$Mode' requires -Filter (e.g. -Filter greatsword)."
        exit 1
    }
    $tests = $allTests | Where-Object { $_.Name -like "*$Filter*" }
} else {
    $tests = $allTests
}

if (-not $tests -or $tests.Count -eq 0) {
    Write-Error "No test files matched filter '$Filter'."
    exit 1
}

Write-Host "[3/3] Running $($tests.Count) test(s) [Mode=$Mode, Jobs=$Jobs]..." -ForegroundColor Cyan

$pool = [runspacefactory]::CreateRunspacePool(1, [Math]::Max(1, $Jobs))
$pool.Open()

$scriptBlock = {
    param($GodotBin, $WorkDir, $TestRelPath)
    Set-Location $WorkDir
    $out = & $GodotBin --headless --path . --fixed-fps 60 -s $TestRelPath 2>&1
    $code = $LASTEXITCODE
    return [PSCustomObject]@{
        File     = $TestRelPath
        ExitCode = $code
        Output   = ($out -join "`n").Trim()
    }
}

$workDir = (Get-Location).Path
$handles = @()
foreach ($t in $tests) {
    $rel = "tests/$($t.Name)"
    $ps = [powershell]::Create()
    $ps.RunspacePool = $pool
    [void]$ps.AddScript($scriptBlock).AddArgument($Godot).AddArgument($workDir).AddArgument($rel)
    $handles += [PSCustomObject]@{
        Pipe   = $ps
        Async  = $ps.BeginInvoke()
        File   = $rel
    }
}

$results = @()
foreach ($h in $handles) {
    $res = $h.Pipe.EndInvoke($h.Async)
    $h.Pipe.Dispose()
    $results += $res
}
$pool.Close()
$pool.Dispose()

$passed = @($results | Where-Object { $_.ExitCode -eq 0 }).Count
$failedList = @($results | Where-Object { $_.ExitCode -ne 0 })
$failed = $failedList.Count

foreach ($f in $failedList) {
    Write-Host "`n--- FAIL: $($f.File) (exit $($f.ExitCode)) ---" -ForegroundColor Red
    Write-Host $f.Output
}

$swTotal.Stop()
$secs = [Math]::Round($swTotal.Elapsed.TotalSeconds, 1)
Write-Host "`n=== SUMMARY: total=$($results.Count) passed=$passed failed=$failed (${secs}s) ===" -ForegroundColor $(if ($failed -eq 0) { "Green" } else { "Red" })

if ($failed -gt 0) { exit 1 }
exit 0

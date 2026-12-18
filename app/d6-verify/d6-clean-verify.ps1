# D6 acceptance #1: clean-dir standalone run (R15 DevOps, independent)
# Design: copy ONLY todaycn.exe to a fresh %TEMP% dir; isolate LOCALAPPDATA;
# offscreen render (zerro-window discipline, plan A)
$ErrorActionPreference = 'Stop'
$ts = Get-Date -Format 'yyyyMMdd-HHmmss'
$srcExe = 'C:\Users\28446\Documents\Craft Anything\todaycn\app\target\release\todaycn.exe'
$cleanDir = Join-Path $env:TEMP "todaycn-d6-clean-$ts"
$isoData  = Join-Path $env:TEMP "todaycn-d6-iso-$ts"
$pngOut   = Join-Path $cleanDir 'd6-clean-tasks.png'
$probe    = 'C:\Users\28446\Documents\Craft Anything\todaycn\app\task11-verify\m0-zero-window-probe.ps1'
$report = [ordered]@{}

# 1) clean dir: copy ONLY the exe
New-Item -ItemType Directory -Path $cleanDir -Force | Out-Null
New-Item -ItemType Directory -Path $isoData -Force | Out-Null
Copy-Item $srcExe (Join-Path $cleanDir 'todaycn.exe') -Force
$filesInClean = @(Get-ChildItem $cleanDir -File -Recurse)
$report['clean_dir'] = $cleanDir
$report['clean_dir_file_count'] = $filesInClean.Count
$report['clean_dir_files'] = ($filesInClean | ForEach-Object { $_.Name }) -join ','
$report['src_exe_hash'] = (Get-FileHash $srcExe -Algorithm SHA256).Hash
$report['clean_exe_hash'] = (Get-FileHash (Join-Path $cleanDir 'todaycn.exe') -Algorithm SHA256).Hash

# 2) launch (offscreen, LOCALAPPDATA isolated)
$psi = [System.Diagnostics.ProcessStartInfo]::new()
$psi.FileName = Join-Path $cleanDir 'todaycn.exe'
$psi.Arguments = "--screenshot `"$pngOut`" --tab tasks"
$psi.WorkingDirectory = $cleanDir
$psi.UseShellExecute = $false
$psi.Environment['LOCALAPPDATA'] = $isoData
$p = [System.Diagnostics.Process]::Start($psi)
$pidVal = $p.Id
$report['process_pid'] = $pidVal

# 3) liveness sampling (offscreen lifecycle ~2s, 200ms interval)
$aliveSamples = @()
$deadBeforeExit = $false
for ($i = 0; $i -lt 12; $i++) {
    Start-Sleep -Milliseconds 200
    try {
        $proc = Get-Process -Id $pidVal -ErrorAction Stop
        $aliveSamples += "t=$([math]::Round(($i+1)*200))ms alive"
    } catch {
        if ($i -lt 4) { $deadBeforeExit = $true }
        break
    }
}
$report['alive_samples'] = $aliveSamples -join ' | '
$report['dead_before_exit_flag'] = $deadBeforeExit

# 4) zero-window parallel probe (M0 tool, visible window count on main desktop)
if (Test-Path $probe) {
    $zw = & $probe -Loop 20 -IntervalMs 50 2>&1 | Out-String
    $report['zero_window_probe_raw'] = $zw.Trim()
} else {
    $report['zero_window_probe_raw'] = 'PROBE_SCRIPT_MISSING'
}

# 5) wait exit + exit code
$exited = $p.WaitForExit(15000)
$report['process_exited'] = $exited
if ($exited) {
    $report['exit_code'] = $p.ExitCode
} else {
    $p.Kill(); $report['exit_code'] = 'KILLED_TIMEOUT'
}

# 6) PNG validation
if (Test-Path $pngOut) {
    Add-Type -AssemblyName System.Drawing
    $img = [System.Drawing.Image]::FromFile($pngOut)
    $report['png_exists'] = $true
    $report['png_size_bytes'] = (Get-Item $pngOut).Length
    $report['png_dimensions'] = "$($img.Width)x$($img.Height)"
    $img.Dispose()
} else {
    $report['png_exists'] = $false
}
# pixel sanity: center pixel of PNG
if ($report['png_exists']) {
    $bmp = New-Object System.Drawing.Bitmap($pngOut)
    $c = $bmp.GetPixel([int]($bmp.Width/2), [int]($bmp.Height/2))
    $bmp.Dispose()
    $report['center_pixel'] = "$($c.R),$($c.G),$($c.B)"
}

# 7) leftover process check
$leftover = @(Get-Process -Name todaycn -ErrorAction SilentlyContinue)
$report['leftover_todaycn_processes'] = $leftover.Count
if ($leftover.Count -gt 0) {
    $leftover | Stop-Process -Force
    $report['leftover_cleaned'] = $true
} else {
    $report['leftover_cleaned'] = $false
}

$report | ConvertTo-Json -Depth 4
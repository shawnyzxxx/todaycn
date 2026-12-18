$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

Add-Type -TypeDefinition @'
using System;
using System.Text;
using System.Runtime.InteropServices;
public class W {
    public delegate bool EnumProc(IntPtr hWnd, IntPtr lParam);
    [DllImport("user32.dll")] public static extern bool EnumWindows(EnumProc cb, IntPtr lParam);
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint pid);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetWindowText(IntPtr hWnd, StringBuilder sb, int max);
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
    [DllImport("user32.dll")] public static extern void mouse_event(uint f, uint dx, uint dy, uint d, UIntPtr e);
    [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr wp, IntPtr lp);
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
    public static void Drag(int sx, int sy, int tx, int ty) {
        SetCursorPos(sx, sy); System.Threading.Thread.Sleep(80);
        mouse_event(0x0002, 0, 0, 0, UIntPtr.Zero);
        int steps = 16;
        for (int i = 1; i <= steps; i++) {
            SetCursorPos(sx + (tx - sx) * i / steps, sy + (ty - sy) * i / steps);
            System.Threading.Thread.Sleep(35);
        }
        System.Threading.Thread.Sleep(80);
        mouse_event(0x0004, 0, 0, 0, UIntPtr.Zero);
    }
}
'@

$exe = 'C:\Users\28446\Documents\Craft Anything\todaycn\app\target\release\todaycn.exe'
Get-Process -Name 'todaycn' -ErrorAction SilentlyContinue | Stop-Process -Force
$iso = Join-Path $env:TEMP 'todaycn-task3-iso-final2'
if (Test-Path $iso) { Remove-Item $iso -Recurse -Force }
New-Item -ItemType Directory -Path $iso -Force | Out-Null
$env:LOCALAPPDATA = $iso

$report = [ordered]@{}

function Get-SidecarWindow {
    $dir = Join-Path $iso 'Today'
    $files = Get-ChildItem $dir -Filter 'launch-*.json' -ErrorAction SilentlyContinue
    if (-not $files) { return $null }
    $f = $files | Sort-Object LastWriteTime -Descending | Select-Object -First 1
    $j = Get-Content $f.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
    return ,[float[]]@($j.window.inner_size[0], $j.window.inner_size[1])
}

function Start-TodayApp {
    $p = Start-Process -FilePath $exe -PassThru
    $h = [IntPtr]::Zero
    for ($i = 0; $i -lt 80; $i++) {
        Start-Sleep -Milliseconds 250
        $p.Refresh()
        if ($p.HasExited) { throw "app exited early with code $($p.ExitCode)" }
        $script:hFound = [IntPtr]::Zero
        $script:tPid = $p.Id
        $cb = [W+EnumProc]{ param($hw, $l)
            $wid = 0
            [void][W]::GetWindowThreadProcessId($hw, [ref]$wid)
            if ($wid -eq $script:tPid) {
                $sb = New-Object System.Text.StringBuilder 256
                [void][W]::GetWindowText($hw, $sb, 256)
                if ($sb.ToString() -eq 'Today') { $script:hFound = $hw; return $false }
            }
            return $true
        }
        [void][W]::EnumWindows($cb, [IntPtr]::Zero)
        if ($script:hFound -ne [IntPtr]::Zero) { $h = $script:hFound; break }
    }
    if ($h -eq [IntPtr]::Zero) { throw 'main window Today not found' }
    Start-Sleep -Seconds 4
    return ,@($p, $h)
}

function Close-TodayApp([System.Diagnostics.Process]$p, [IntPtr]$h, [string]$label) {
    [void][W]::PostMessage($h, 0x0010, [IntPtr]::Zero, [IntPtr]::Zero) # WM_CLOSE
    if ($p.WaitForExit(10000)) { $report["${label}_close"] = "closed via WM_CLOSE exit=$($p.ExitCode)" }
    else { $p.Kill(); $p.WaitForExit(); $report["${label}_close"] = 'WM_CLOSE ignored within 10s; force killed (30-frame persist keeps last size)' }
}

function Drag-Resize([IntPtr]$h, [float[]]$innerTarget, [string]$label) {
    $r = New-Object W+RECT
    [void][W]::GetWindowRect($h, [ref]$r)
    $curInner = Get-SidecarWindow
    $dx = [int][Math]::Round($innerTarget[0] - $curInner[0])
    $dy = [int][Math]::Round($innerTarget[1] - $curInner[1])
    $sx = $r.Right - 2; $sy = $r.Bottom - 2
    $report["${label}_drag"] = "src=($sx,$sy) delta=($dx,$dy)"
    [W]::Drag($sx, $sy, $sx + $dx, $sy + $dy)
    Start-Sleep -Seconds 4
    $v = Get-SidecarWindow
    $report[$label] = $v
    $report["${label}_outer"] = "w=$($r.Right-$r.Left) h=$($r.Bottom-$r.Top)"
}

# ---- a/e: first run, no config -> stock default 1195x799 ----
$sp = Start-TodayApp
$p = $sp[0]; $h = $sp[1]
$side1 = Get-SidecarWindow
$report.first_run_inner = $side1
$report.first_run_default_ok = ($null -ne $side1 -and [Math]::Abs($side1[0]-1195.0) -le 2 -and [Math]::Abs($side1[1]-799.0) -le 2)

# ---- b: grow window (drag resize) to ~1280x860 ----
Drag-Resize $h ([float[]]@(1280.0, 860.0)) 'stretched'
$side2 = $report.stretched

# ---- c: close, relaunch, size restored within 2px ----
Close-TodayApp $p $h 'first'
$sp = Start-TodayApp
$p2 = $sp[0]; $h2 = $sp[1]
$side3 = Get-SidecarWindow
$report.relaunch_inner = $side3
$report.relaunch_diff_px = if ($null -eq $side2 -or $null -eq $side3) { $null } else { [float[]]@([Math]::Abs($side3[0]-$side2[0]), [Math]::Abs($side3[1]-$side2[1])) }
$report.relaunch_ok = ($null -ne $side3 -and [Math]::Abs($side3[0]-$side2[0]) -le 2 -and [Math]::Abs($side3[1]-$side2[1]) -le 2)

# ---- d: try to shrink below 900x600 -> min constraint enforced ----
$cur = Get-SidecarWindow
$target = @([Math]::Max(700.0, $cur[0]-300.0), [Math]::Max(500.0, $cur[1]-250.0))
Drag-Resize $h2 $target 'shrink'
$side4 = $report.shrink
Close-TodayApp $p2 $h2 'second'
$sp = Start-TodayApp
$p3 = $sp[0]; $h3 = $sp[1]
$side5 = Get-SidecarWindow
$report.min_relaunch_inner = $side5
$report.min_enforced_ok = ($null -ne $side5 -and $side5[0] -ge 900.0 -and $side5[1] -ge 600.0)
$report.min_clamp_during_run = ($null -ne $side4 -and $side4[0] -ge 900.0 -and $side4[1] -ge 600.0)
Close-TodayApp $p3 $h3 'third'

$report.sidecar_dir = Join-Path $iso 'Today'
$report.iso = $iso
$json = $report | ConvertTo-Json -Depth 4
$out = Join-Path $env:TEMP 'todaycn-task3-final2-report.json'
Set-Content -Path $out -Value $json -Encoding UTF8
$json
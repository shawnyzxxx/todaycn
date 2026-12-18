$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
Add-Type -AssemblyName System.Drawing
Add-Type -TypeDefinition @'
using System;
using System.Text;
using System.Runtime.InteropServices;
public class W3 {
    public delegate bool EnumProc(IntPtr hWnd, IntPtr lParam);
    [DllImport("user32.dll")] public static extern bool EnumWindows(EnumProc cb, IntPtr lParam);
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint pid);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetWindowText(IntPtr hWnd, StringBuilder sb, int max);
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
    [DllImport("user32.dll")] public static extern void mouse_event(uint f, uint dx, uint dy, uint d, UIntPtr e);
    [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr wp, IntPtr lp);
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
    public static void DragAsync(int sx, int sy, int tx, int ty) {
        // press, then move in steps with pause so caller can snapshot mid-drag
        SetCursorPos(sx, sy); System.Threading.Thread.Sleep(120);
        mouse_event(0x0002, 0, 0, 0, UIntPtr.Zero);
        int steps = 12;
        for (int i = 1; i <= steps; i++) {
            SetCursorPos(sx + (tx - sx) * i / steps, sy + (ty - sy) * i / steps);
            System.Threading.Thread.Sleep(60);
        }
    }
    public static void Drop() { System.Threading.Thread.Sleep(120); mouse_event(0x0004, 0, 0, 0, UIntPtr.Zero); }
}
'@

$exe = 'C:\Users\28446\Documents\Craft Anything\todaycn\app\target\release\todaycn.exe'
Get-Process -Name 'todaycn' -ErrorAction SilentlyContinue | Stop-Process -Force
$iso = Join-Path $env:TEMP 'todaycn-t11-iso2'
if (Test-Path $iso) { Remove-Item $iso -Recurse -Force }
New-Item -ItemType Directory -Path $iso -Force | Out-Null
$env:LOCALAPPDATA = $iso
$out = Join-Path $env:TEMP 'todaycn-t11-repro2'
if (Test-Path $out) { Remove-Item $out -Recurse -Force }
New-Item -ItemType Directory -Path $out -Force | Out-Null

function Find-TodayWindow([int]$procId) {
    $script:hFound = [IntPtr]::Zero
    $cb = [W3+EnumProc]{ param($hw, $l)
        $wid = 0
        [void][W3]::GetWindowThreadProcessId($hw, [ref]$wid)
        if ($wid -eq $procId) {
            $sb = New-Object System.Text.StringBuilder 256
            [void][W3]::GetWindowText($hw, $sb, 256)
            if ($sb.ToString() -eq 'Today') { $script:hFound = $hw; return $false }
        }
        return $true
    }
    for ($i = 0; $i -lt 80 -and $script:hFound -eq [IntPtr]::Zero; $i++) {
        [void][W3]::EnumWindows($cb, [IntPtr]::Zero)
        if ($script:hFound -eq [IntPtr]::Zero) { Start-Sleep -Milliseconds 250 }
    }
    return $script:hFound
}

function Save-ClientShot([IntPtr]$h, [string]$path) {
    $wr = New-Object W3+RECT; $cr = New-Object W3+RECT
    [void][W3]::GetWindowRect($h, [ref]$wr)
    [void][W3]::GetClientRect($h, [ref]$cr)
    # client origin in screen space = window origin + (nonclient width, caption height approx)
    # use DwmGetWindowAttribute? simpler: capture whole window rect then crop frame widths by comparing
    $wAll = $wr.Right - $wr.Left; $hAll = $wr.Bottom - $wr.Top
    $bmp = New-Object System.Drawing.Bitmap($wAll, $hAll)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.CopyFromScreen($wr.Left, $wr.Top, 0, 0, (New-Object System.Drawing.Size($wAll, $hAll)))
    $g.Dispose()
    $bmp.Save($path, [System.Drawing.Imaging.ImageFormat]::Png)
    $bmp.Dispose()
}

function ScanShot([string]$path) {
    $bmp = [System.Drawing.Bitmap]::FromFile($path)
    $w = $bmp.Width; $h = $bmp.Height
    $dark = 0; $samples = 0
    # scan client-ish region: skip outer 8px frame shadow, scan remainder grid every 5px
    for ($y = 9; $y -lt $h - 9; $y += 4) {
        for ($x = 9; $x -lt $w - 9; $x += 4) {
            $c = $bmp.GetPixel($x, $y); $samples++
            if ($c.R -lt 45 -and $c.G -lt 45 -and $c.B -lt 45) { $dark++ }
        }
    }
    $bmp.Dispose()
    return [pscustomobject]@{ w=$w; h=$h; dark=$dark; samples=$samples; pct=[math]::Round(100.0*$dark/[math]::Max(1,$samples),3) }
}

$report = [ordered]@{}
$p = Start-Process -FilePath $exe -PassThru
$h = Find-TodayWindow $p.Id
if ($h -eq [IntPtr]::Zero) { throw "window not found" }
Start-Sleep -Seconds 4

$r = New-Object W3+RECT; [void][W3]::GetWindowRect($h, [ref]$r)
$report.before_outer = "($($r.Left),$($r.Top))-($($r.Right),$($r.Bottom))"

# baseline client shot
Save-ClientShot $h (Join-Path $out 'm0_before.png')

# begin drag (large: +700 x +500)
$sx = $r.Right - 2; $sy = $r.Bottom - 2
[W3]::DragAsync($sx, $sy, $sx + 700, $sy + 500)
# snapshot mid-drag after ~5 steps
Start-Sleep -Milliseconds 300
Save-ClientShot $h (Join-Path $out 'm1_mid_drag.png')
# finish drag
[W3]::Drop(); Start-Sleep -Milliseconds 100
Save-ClientShot $h (Join-Path $out 'm2_just_dropped.png')
Start-Sleep -Seconds 2
Save-ClientShot $h (Join-Path $out 'm3_settled.png')

$r2 = New-Object W3+RECT; [void][W3]::GetWindowRect($h, [ref]$r2)
$report.after_outer = "($($r2.Left),$($r2.Top))-($($r2.Right),$($r2.Bottom))"
$report.m0 = ScanShot (Join-Path $out 'm0_before.png')
$report.m1 = ScanShot (Join-Path $out 'm1_mid_drag.png')
$report.m2 = ScanShot (Join-Path $out 'm2_just_dropped.png')
$report.m3 = ScanShot (Join-Path $out 'm3_settled.png')

[void][W3]::PostMessage($h, 0x0010, [IntPtr]::Zero, [IntPtr]::Zero)
if (-not $p.WaitForExit(8000)) { $p.Kill(); $p.WaitForExit() }

$report.out = $out
$json = $report | ConvertTo-Json -Depth 5
Set-Content -Path (Join-Path $out 'repro2-report.json') -Value $json -Encoding UTF8
$json
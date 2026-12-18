$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
Add-Type -AssemblyName System.Drawing
Add-Type -TypeDefinition @'
using System;
using System.Text;
using System.Runtime.InteropServices;
public class W4 {
    public delegate bool EnumProc(IntPtr hWnd, IntPtr lParam);
    [DllImport("user32.dll")] public static extern bool EnumWindows(EnumProc cb, IntPtr lParam);
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint pid);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetWindowText(IntPtr hWnd, StringBuilder sb, int max);
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] public static extern bool MoveWindow(IntPtr h, int x, int y, int w, int ht, bool repaint);
    [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
    [DllImport("user32.dll")] public static extern void mouse_event(uint f, uint dx, uint dy, uint d, UIntPtr e);
    [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr wp, IntPtr lp);
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
    public static void Drag(int sx, int sy, int tx, int ty, int steps, int pauseMs) {
        SetCursorPos(sx, sy); System.Threading.Thread.Sleep(120);
        mouse_event(0x0002, 0, 0, 0, UIntPtr.Zero);
        for (int i = 1; i <= steps; i++) {
            SetCursorPos(sx + (tx - sx) * i / steps, sy + (ty - sy) * i / steps);
            System.Threading.Thread.Sleep(pauseMs);
        }
        System.Threading.Thread.Sleep(150);
        mouse_event(0x0004, 0, 0, 0, UIntPtr.Zero);
    }
}
'@

$exe = 'C:\Users\28446\Documents\Craft Anything\todaycn\app\target\release\todaycn.exe'
Get-Process -Name 'todaycn' -ErrorAction SilentlyContinue | Stop-Process -Force
$iso = Join-Path $env:TEMP 'todaycn-t11-iso3'
if (Test-Path $iso) { Remove-Item $iso -Recurse -Force }
New-Item -ItemType Directory -Path $iso -Force | Out-Null
$env:LOCALAPPDATA = $iso
$out = Join-Path $env:TEMP 'todaycn-t11-repro3'
if (Test-Path $out) { Remove-Item $out -Recurse -Force }
New-Item -ItemType Directory -Path $out -Force | Out-Null

function Find-TodayWindow([int]$procId) {
    $script:hFound = [IntPtr]::Zero
    $cb = [W4+EnumProc]{ param($hw, $l)
        $wid = 0
        [void][W4]::GetWindowThreadProcessId($hw, [ref]$wid)
        if ($wid -eq $procId) {
            $sb = New-Object System.Text.StringBuilder 256
            [void][W4]::GetWindowText($hw, $sb, 256)
            if ($sb.ToString() -eq 'Today') { $script:hFound = $hw; return $false }
        }
        return $true
    }
    for ($i = 0; $i -lt 80 -and $script:hFound -eq [IntPtr]::Zero; $i++) {
        [void][W4]::EnumWindows($cb, [IntPtr]::Zero)
        if ($script:hFound -eq [IntPtr]::Zero) { Start-Sleep -Milliseconds 250 }
    }
    return $script:hFound
}

function Save-WinShot([IntPtr]$h, [string]$path) {
    $wr = New-Object W4+RECT
    [void][W4]::GetWindowRect($h, [ref]$wr)
    $w = $wr.Right - $wr.Left; $ht = $wr.Bottom - $wr.Top
    $bmp = New-Object System.Drawing.Bitmap($w, $ht)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.CopyFromScreen($wr.Left, $wr.Top, 0, 0, (New-Object System.Drawing.Size($w, $ht)))
    $g.Dispose(); $bmp.Save($path, [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
    return ,@($wr.Left, $wr.Top, $wr.Right, $wr.Bottom)
}

function ScanShot([string]$path) {
    $bmp = [System.Drawing.Bitmap]::FromFile($path)
    $w = $bmp.Width; $h = $bmp.Height
    $dark = 0; $samples = 0
    $rows = New-Object System.Collections.ArrayList
    for ($y = 0; $y -lt $h; $y += 3) {
        $rowDark = 0
        for ($x = 0; $x -lt $w; $x += 3) {
            $c = $bmp.GetPixel($x, $y); $samples++
            if ($c.R -lt 45 -and $c.G -lt 45 -and $c.B -lt 45) { $dark++; $rowDark++ }
        }
        if ($rowDark -gt 10) { [void]$rows.Add("y=$y dark=$rowDark") }
    }
    $bmp.Dispose()
    return [pscustomobject]@{ w=$w; h=$h; dark=$dark; samples=$samples; pct=[math]::Round(100.0*$dark/[math]::Max(1,$samples),3); darkRows=($rows -join '; ') }
}

$report = [ordered]@{}
$p = Start-Process -FilePath $exe -PassThru
$h = Find-TodayWindow $p.Id
if ($h -eq [IntPtr]::Zero) { throw "window not found" }
Start-Sleep -Seconds 4

# move window to top-left so we have headroom to grow
[void][W4]::MoveWindow($h, 8, 8, 1211, 838, $true)
Start-Sleep -Seconds 2
$report.m0_outer = (Save-WinShot $h (Join-Path $out 'v3_0_before.png'))
$report.m0 = ScanShot (Join-Path $out 'v3_0_before.png')

# grow toward bottom-right within working area 1920x1040: target outer ~1870x1010
$r = New-Object W4+RECT; [void][W4]::GetWindowRect($h, [ref]$r)
$sx = $r.Right - 2; $sy = $r.Bottom - 2
[W4]::Drag($sx, $sy, $sx + 630, $sy + 180, 20, 80)
Start-Sleep -Milliseconds 50
$report.m1_mid1_outer = (Save-WinShot $h (Join-Path $out 'v3_1_mid1.png'))
$report.m1 = ScanShot (Join-Path $out 'v3_1_mid1.png')
Start-Sleep -Milliseconds 400
$report.m2_mid2_outer = (Save-WinShot $h (Join-Path $out 'v3_2_mid2.png'))
$report.m2 = ScanShot (Join-Path $out 'v3_2_mid2.png')
Start-Sleep -Seconds 2
$report.m3_done_outer = (Save-WinShot $h (Join-Path $out 'v3_3_done.png'))
$report.m3 = ScanShot (Join-Path $out 'v3_3_done.png')

# try second, more aggressive grow toward right edge only
$r2 = New-Object W4+RECT; [void][W4]::GetWindowRect($h, [ref]$r2)
$sx2 = $r2.Right - 2; $sy2 = $r2.Top + 60  # grab right edge middle, pull right
[W4]::Drag($sx2, $sy2, $sx2 + 470, $sy2, 20, 80)
Start-Sleep -Milliseconds 300
$report.m4_right_outer = (Save-WinShot $h (Join-Path $out 'v3_4_right.png'))
$report.m4 = ScanShot (Join-Path $out 'v3_4_right.png')
Start-Sleep -Seconds 2
$report.m5_right_done_outer = (Save-WinShot $h (Join-Path $out 'v3_5_right_done.png'))
$report.m5 = ScanShot (Join-Path $out 'v3_5_right_done.png')

[void][W4]::PostMessage($h, 0x0010, [IntPtr]::Zero, [IntPtr]::Zero)
if (-not $p.WaitForExit(8000)) { $p.Kill(); $p.WaitForExit() }

$report.out = $out
$json = $report | ConvertTo-Json -Depth 5
Set-Content -Path (Join-Path $out 'repro3-report.json') -Value $json -Encoding UTF8
$json
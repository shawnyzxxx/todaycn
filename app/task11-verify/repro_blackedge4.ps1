$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
Add-Type -AssemblyName System.Drawing
Add-Type -TypeDefinition @'
using System;
using System.Text;
using System.Runtime.InteropServices;
public class W5 {
    public delegate bool EnumProc(IntPtr hWnd, IntPtr lParam);
    [DllImport("user32.dll")] public static extern bool EnumWindows(EnumProc cb, IntPtr lParam);
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint pid);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetWindowText(IntPtr hWnd, StringBuilder sb, int max);
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint flags);
    [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr wp, IntPtr lp);
    [DllImport("dwmapi.dll")] public static extern int DwmGetWindowAttribute(IntPtr hwnd, int attr, out RECT rect, int size);
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
    public static void WinPos(IntPtr h, int x, int y, int w, int ht) {
        SetWindowPos(h, IntPtr.Zero, x, y, w, ht, 0x0040 /*SWP_NOACTIVATE*/ | 0x0010 /*SWP_NOZORDER*/);
    }
}
'@

$exe = 'C:\Users\28446\Documents\Craft Anything\todaycn\app\target\release\todaycn.exe'
Get-Process -Name 'todaycn' -ErrorAction SilentlyContinue | Stop-Process -Force
$iso = Join-Path $env:TEMP 'todaycn-t11-iso4'
if (Test-Path $iso) { Remove-Item $iso -Recurse -Force }
New-Item -ItemType Directory -Path $iso -Force | Out-Null
$env:LOCALAPPDATA = $iso
$out = Join-Path $env:TEMP 'todaycn-t11-repro4'
if (Test-Path $out) { Remove-Item $out -Recurse -Force }
New-Item -ItemType Directory -Path $out -Force | Out-Null

function Find-TodayWindow([int]$procId) {
    $script:hFound = [IntPtr]::Zero
    $cb = [W5+EnumProc]{ param($hw, $l)
        $wid = 0
        [void][W5]::GetWindowThreadProcessId($hw, [ref]$wid)
        if ($wid -eq $procId) {
            $sb = New-Object System.Text.StringBuilder 256
            [void][W5]::GetWindowText($hw, $sb, 256)
            if ($sb.ToString() -eq 'Today') { $script:hFound = $hw; return $false }
        }
        return $true
    }
    for ($i = 0; $i -lt 80 -and $script:hFound -eq [IntPtr]::Zero; $i++) {
        [void][W5]::EnumWindows($cb, [IntPtr]::Zero)
        if ($script:hFound -eq [IntPtr]::Zero) { Start-Sleep -Milliseconds 250 }
    }
    return $script:hFound
}

function Save-WinShot([IntPtr]$h, [string]$path) {
    $wr = New-Object W5+RECT
    [void][W5]::GetWindowRect($h, [ref]$wr)
    # use DWMWA_EXTENDED_FRAME_BOUNDS (attr 9) for true client-extended bounds
    $eb = New-Object W5+RECT
    [void][W5]::DwmGetWindowAttribute($h, 9, [ref]$eb, 16)
    $x = $eb.Left; $y = $eb.Top; $w = $eb.Right - $eb.Left; $ht = $eb.Bottom - $eb.Top
    $bmp = New-Object System.Drawing.Bitmap($w, $ht)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.CopyFromScreen($x, $y, 0, 0, (New-Object System.Drawing.Size($w, $ht)))
    $g.Dispose(); $bmp.Save($path, [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
    return ,@($eb.Left, $eb.Top, $eb.Right, $eb.Bottom)
}

function ScanShot([string]$path) {
    $bmp = [System.Drawing.Bitmap]::FromFile($path)
    $w = $bmp.Width; $h = $bmp.Height
    $dark = 0; $samples = 0
    $darkRows = New-Object System.Collections.ArrayList
    for ($y = 0; $y -lt $h; $y += 2) {
        $rowDark = 0
        for ($x = 0; $x -lt $w; $x += 2) {
            $c = $bmp.GetPixel($x, $y); $samples++
            if ($c.R -lt 45 -and $c.G -lt 45 -and $c.B -lt 45) { $dark++; $rowDark++ }
        }
        if ($rowDark -gt 6) { [void]$darkRows.Add("y=$y dark=$rowDark") }
    }
    $bmp.Dispose()
    return [pscustomobject]@{ w=$w; h=$h; dark=$dark; samples=$samples; pct=[math]::Round(100.0*$dark/[math]::Max(1,$samples),3); darkRows=($darkRows -join '; ') }
}

$report = [ordered]@{}
$p = Start-Process -FilePath $exe -PassThru
$h = Find-TodayWindow $p.Id
if ($h -eq [IntPtr]::Zero) { throw "window not found" }
Start-Sleep -Seconds 4

$report.m0_outer = (Save-WinShot $h (Join-Path $out 'w4_0_before.png'))
$report.m0 = ScanShot (Join-Path $out 'w4_0_before.png')

# SetWindowPos enlarge to 1600x1000 at (10,10)
[void][W5]::WinPos($h, 10, 10, 1600, 1000)
Start-Sleep -Milliseconds 60
$report.m1_immediate_outer = (Save-WinShot $h (Join-Path $out 'w4_1_immediate.png'))
$report.m1 = ScanShot (Join-Path $out 'w4_1_immediate.png')
Start-Sleep -Seconds 2
$report.m2_settled_outer = (Save-WinShot $h (Join-Path $out 'w4_2_settled.png'))
$report.m2 = ScanShot (Join-Path $out 'w4_2_settled.png')

# enlarge again to 1860x1030 (near full screen)
[void][W5]::WinPos($h, 10, 10, 1860, 1030)
Start-Sleep -Milliseconds 60
$report.m3_immediate_outer = (Save-WinShot $h (Join-Path $out 'w4_3_immediate.png'))
$report.m3 = ScanShot (Join-Path $out 'w4_3_immediate.png')
Start-Sleep -Seconds 2
$report.m4_settled_outer = (Save-WinShot $h (Join-Path $out 'w4_4_settled.png'))
$report.m4 = ScanShot (Join-Path $out 'w4_4_settled.png')

[void][W5]::PostMessage($h, 0x0010, [IntPtr]::Zero, [IntPtr]::Zero)
if (-not $p.WaitForExit(8000)) { $p.Kill(); $p.WaitForExit() }

$report.out = $out
$json = $report | ConvertTo-Json -Depth 5
Set-Content -Path (Join-Path $out 'repro4-report.json') -Value $json -Encoding UTF8
$json
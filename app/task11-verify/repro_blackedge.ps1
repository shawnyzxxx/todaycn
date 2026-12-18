# Reproduce the "black edge after enlarge" defect (T-11 / E-098 target).
# Real user path: drag the bottom-right corner to enlarge, then screenshot the window
# and scan pixels for pure-black / unpainted regions.
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
Add-Type -AssemblyName System.Drawing

Add-Type -TypeDefinition @'
using System;
using System.Text;
using System.Runtime.InteropServices;
public class W2 {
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
        SetCursorPos(sx, sy); System.Threading.Thread.Sleep(100);
        mouse_event(0x0002, 0, 0, 0, UIntPtr.Zero);
        int steps = 24;
        for (int i = 1; i <= steps; i++) {
            SetCursorPos(sx + (tx - sx) * i / steps, sy + (ty - sy) * i / steps);
            System.Threading.Thread.Sleep(50);
        }
        System.Threading.Thread.Sleep(150);
        mouse_event(0x0004, 0, 0, 0, UIntPtr.Zero);
    }
}
'@

$exe = 'C:\Users\28446\Documents\Craft Anything\todaycn\app\target\release\todaycn.exe'
Get-Process -Name 'todaycn' -ErrorAction SilentlyContinue | Stop-Process -Force
$iso = Join-Path $env:TEMP 'todaycn-t11-iso'
if (Test-Path $iso) { Remove-Item $iso -Recurse -Force }
New-Item -ItemType Directory -Path $iso -Force | Out-Null
$env:LOCALAPPDATA = $iso

$out = Join-Path $env:TEMP 'todaycn-t11-repro'
if (Test-Path $out) { Remove-Item $out -Recurse -Force }
New-Item -ItemType Directory -Path $out -Force | Out-Null

function Find-TodayWindow([int]$procId) {
    $h = [IntPtr]::Zero
    $script:hFound = [IntPtr]::Zero
    $cb = [W2+EnumProc]{ param($hw, $l)
        $wid = 0
        [void][W2]::GetWindowThreadProcessId($hw, [ref]$wid)
        if ($wid -eq $procId) {
            $sb = New-Object System.Text.StringBuilder 256
            [void][W2]::GetWindowText($hw, $sb, 256)
            if ($sb.ToString() -eq 'Today') { $script:hFound = $hw; return $false }
        }
        return $true
    }
    for ($i = 0; $i -lt 80 -and $script:hFound -eq [IntPtr]::Zero; $i++) {
        [void][W2]::EnumWindows($cb, [IntPtr]::Zero)
        if ($script:hFound -eq [IntPtr]::Zero) { Start-Sleep -Milliseconds 250 }
    }
    return $script:hFound
}

function Save-WindowShot([IntPtr]$h, [string]$path) {
    $r = New-Object W2+RECT
    [void][W2]::GetWindowRect($h, [ref]$r)
    $w = $r.Right - $r.Left; $ht = $r.Bottom - $r.Top
    $bmp = New-Object System.Drawing.Bitmap($w, $ht)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.CopyFromScreen($r.Left, $r.Top, 0, 0, (New-Object System.Drawing.Size($w, $ht)))
    $bmp.Save($path, [System.Drawing.Imaging.ImageFormat]::Png)
    $g.Dispose(); $bmp.Dispose()
    return ,@($w, $ht, $r.Left, $r.Top)
}

function Scan-Shot([string]$path) {
    $bmp = [System.Drawing.Bitmap]::FromFile($path)
    $w = $bmp.Width; $h = $bmp.Height
    # sampled scan: full edge rows/cols + interior grid
    $black = 0; $samples = 0
    $edgeBlack = 0; $edgeSamples = 0
    for ($y = 0; $y -lt $h; $y++) {
        for ($x = 0; $x -lt $w; $x++) {
            $px = $bmp.GetPixel($x, $y)
            $isEdge = ($x -lt 4 -or $y -lt 4 -or $x -ge $w - 4 -or $y -ge $h - 4)
            if (-not $isEdge -and (($x % 7) -ne 0 -or ($y % 7) -ne 0)) { continue }
            $samples++; if ($isEdge) { $edgeSamples++ }
            if ($px.R -lt 30 -and $px.G -lt 30 -and $px.B -lt 30) {
                $black++
                if ($isEdge) { $edgeBlack++ }
            }
        }
    }
    $bmp.Dispose()
    return [pscustomobject]@{ w=$w; h=$h; black=$black; samples=$samples; edgeBlack=$edgeBlack; edgeSamples=$edgeSamples; blackPct=[math]::Round(100.0*$black/[math]::Max(1,$samples),2) }
}

$report = [ordered]@{}
$p = Start-Process -FilePath $exe -PassThru
$h1 = Find-TodayWindow $p.Id
if ($h1 -eq [IntPtr]::Zero) { throw "Today window not found for pid $($p.Id)" }
Start-Sleep -Seconds 4

$report.before_size = (Save-WindowShot $h1 (Join-Path $out 'before.png'))[0..1]
$report.before_scan = Scan-Shot (Join-Path $out 'before.png')

# enlarge by dragging bottom-right corner outward (+420, +300)
$r = New-Object W2+RECT
[void][W2]::GetWindowRect($h1, [ref]$r)
$sx = $r.Right - 2; $sy = $r.Bottom - 2
[W2]::Drag($sx, $sy, $sx + 420, $sy + 300)
Start-Sleep -Seconds 2

$sz = Save-WindowShot $h1 (Join-Path $out 'after_enlarge.png')
$report.after_size = $sz[0..1]
$report.after_enlarge_scan = Scan-Shot (Join-Path $out 'after_enlarge.png')

# also try windows key resize via SetWindowPos for comparison (known: may not trigger egui inner_rect)
$report.notes = 'drag was real user path (mouse), SetWindowPos skipped per E-016'

# close
[void][W2]::PostMessage($h1, 0x0010, [IntPtr]::Zero, [IntPtr]::Zero)
if (-not $p.WaitForExit(8000)) { $p.Kill(); $p.WaitForExit() }

$report.out = $out
$json = $report | ConvertTo-Json -Depth 5
Set-Content -Path (Join-Path $out 'repro-report.json') -Value $json -Encoding UTF8
$json
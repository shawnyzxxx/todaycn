# DEF-06 像素遮挡探测（R11）— 无参数版：扫描底部行颜色分段 + 蓝色按钮定位
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing
$Img = "C:\Users\28446\Documents\Craft Anything\todaycn\app\def6-verify\mine-shot-tasks.png"
$Label = "tasks"
$bmp = [System.Drawing.Bitmap]::FromFile($Img)
$W = $bmp.Width; $H = $bmp.Height
Write-Host "=== $Label $($W)x$($H) ==="
$scanY = [int]($H * 0.90)
$segments = @()
$prev = $null; $start = -1
for ($x = 0; $x -lt $W; $x++) {
    $c = $bmp.GetPixel($x, $scanY)
    $key = ("{0:X2}{1:X2}{2:X2}" -f $c.R, $c.G, $c.B)
    if ($key -ne $prev) {
        if ($start -ge 0) { $segments += [pscustomobject]@{ Start = $start; End = $x - 1; Col = $prev; Len = ($x - $start) } }
        $prev = $key; $start = $x
    }
}
if ($start -ge 0) { $segments += [pscustomobject]@{ Start = $start; End = $W - 1; Col = $prev; Len = ($W - $start) } }
Write-Host "--- color segments @ y=$scanY (len>=25) ---"
$segments | Where-Object { $_.Len -ge 25 } | ForEach-Object {
    $flags = @()
    if ($_.Start -lt 380 -and $_.End -gt 380) { $flags += "CROSSES_RAIL_EDGE" }
    if ($_.Col -eq "FFFFFF") { $flags += "WHITE" }
    if ($_.Col -eq "E3F0FF") { $flags += "BUBBLE_MINE" }
    Write-Host ("x[{0,4}..{1,4}] len={2,4} #{3} {4}" -f $_.Start, $_.End, $_.Len, $_.Col, ($flags -join ","))
}
$blueCount = 0; $minBx = $W; $maxBx = -1; $minBy = $H; $maxBy = -1
for ($y = [int]($H * 0.75); $y -lt $H; $y++) {
    for ($x = 0; $x -lt [Math]::Min(420, $W); $x++) {
        $c = $bmp.GetPixel($x, $y)
        if ([Math]::Abs($c.R - 0x00) -le 40 -and [Math]::Abs($c.G - 0x7A) -le 40 -and [Math]::Abs($c.B - 0xFF) -le 40) {
            $blueCount++
            if ($x -lt $minBx) { $minBx = $x }; if ($x -gt $maxBx) { $maxBx = $x }
            if ($y -lt $minBy) { $minBy = $y }; if ($y -gt $maxBy) { $maxBy = $y }
        }
    }
}
if ($blueCount -gt 0) {
    Write-Host "BLUE_BTN bbox x[$minBx..$maxBx] y[$minBy..$maxBy] px=$blueCount (w=$($maxBx-$minBx+1) h=$($maxBy-$minBy+1)) rail_inside=$($maxBx -lt 380)"
} else {
    Write-Host "BLUE_BTN NOT FOUND in x<420,y>0.75h"
}
$bmp.Dispose()
Write-Host "=== end $Label ==="
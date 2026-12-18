# DEF-06 当前版现场裁切（R11）
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing
$In = "C:\Users\28446\Documents\Craft Anything\todaycn\app\def6-verify\E-032-mine-before.png"
$OutDir = "C:\Users\28446\Documents\Craft Anything\todaycn\app\def6-verify"
$src = [System.Drawing.Bitmap]::FromFile($In)
Write-Host "src=$($src.Width)x$($src.Height)"
function Crop-Save([double]$fx,[double]$fy,[double]$fw,[double]$fh,[double]$scale,[string]$name){
    $x=[int]($src.Width*$fx); $y=[int]($src.Height*$fy)
    $w=[int]($src.Width*$fw); $h=[int]($src.Height*$fh)
    $x=[Math]::Max(0,$x); $y=[Math]::Max(0,$y)
    $w=[Math]::Min($src.Width-$x,$w); $h=[Math]::Min($src.Height-$y,$h)
    $r=[System.Drawing.Rectangle]::new($x,$y,$w,$h)
    $bmp=$src.Clone($r,$src.PixelFormat)
    $out=New-Object System.Drawing.Bitmap([int]($w*$scale),[int]($h*$scale))
    $g=[System.Drawing.Graphics]::FromImage($out)
    $g.InterpolationMode=[System.Drawing.Drawing2D.InterpolationMode]::NearestNeighbor
    $g.PixelOffsetMode=[System.Drawing.Drawing2D.PixelOffsetMode]::Half
    $g.DrawImage($bmp,0,0,$out.Width,$out.Height)
    $g.Dispose(); $bmp.Dispose()
    $p=Join-Path $OutDir $name
    $out.Save($p,[System.Drawing.Imaging.ImageFormat]::Png)
    $out.Dispose()
    Write-Host "$name : rect($x,$y,$w,$h) -> $p"
}
# 底部整条（含 composer 与右侧内容底）
Crop-Save 0.00 0.78 1.00 0.22 2 "mine-composer-full.png"
# 左侧 rail 底部输入区放大 3x
Crop-Save 0.00 0.80 0.32 0.20 3 "mine-composer-left.png"
$src.Dispose()
Write-Host "DONE"
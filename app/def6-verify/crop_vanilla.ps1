# DEF-06 基准裁切工具（R11）— 无参数版本
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing
$In = "C:\Users\28446\Documents\Craft Anything\todaycn\app\def6-verify\E-030-original-home.png"
$OutDir = "C:\Users\28446\Documents\Craft Anything\todaycn\app\def6-verify"
$src = [System.Drawing.Bitmap]::FromFile($In)
Write-Host "src=$($src.Width)x$($src.Height)"
function Crop-Save([double]$fx,[double]$fy,[double]$fw,[double]$fh,[double]$scale,[string]$name){
    $x=[int]($src.Width*$fx); $y=[int]($src.Height*$fy)
    $w=[int]($src.Width*$fw); $h=[int]($src.Height*$fh)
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
Crop-Save 0.00 0.00 0.30 0.15 3 "vanilla-top-left.png"
Crop-Save 0.00 0.20 0.30 0.55 2 "vanilla-rail.png"
Crop-Save 0.00 0.80 0.30 0.20 3 "vanilla-composer.png"
Crop-Save 0.30 0.00 0.70 0.80 2 "vanilla-right.png"
$src.Dispose()
Write-Host "DONE"
# DEF-06 按钮行精确 RGB dump：y=760，x=330..400，每像素
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing
$bmp = [System.Drawing.Bitmap]::FromFile("C:\Users\28446\Documents\Craft Anything\todaycn\app\def6-verify\mine-shot-tasks.png")
$y=760
$out=""
for($x=330;$x -le 400;$x++){
    $c=$bmp.GetPixel($x,$y)
    $out += ("x{0}#{1:X2}{2:X2}{3:X2} " -f $x,$c.R,$c.G,$c.B)
}
Write-Host $out
# 垂直中心定位：x=370 列，y=730..790
$out2=""
for($yy=730;$yy -le 790;$yy+=2){
    $c=$bmp.GetPixel(370,$yy)
    $out2 += ("y{0}#{1:X2}{2:X2}{3:X2} " -f $yy,$c.R,$c.G,$c.B)
}
Write-Host $out2
$bmp.Dispose()
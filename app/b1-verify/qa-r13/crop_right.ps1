# 裁剪右侧区域 x 210..400, y 88..110 放大 10x
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$src = [System.Drawing.Image]::FromFile('C:\Users\28446\Documents\Craft Anything\todaycn\app\b1-verify\qa-r13\qa_seed_window.png')
$bmp = New-Object System.Drawing.Bitmap $src
$w = 190; $h = 22
$scale = 10
$zoomed = New-Object System.Drawing.Bitmap -ArgumentList ([int]($w*$scale)), ([int]($h*$scale))
$g = [System.Drawing.Graphics]::FromImage($zoomed)
$g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::NearestNeighbor
$crop = New-Object System.Drawing.Rectangle(210, 88, $w, $h)
$g.DrawImage($bmp, (New-Object System.Drawing.Rectangle(0,0,$zoomed.Width,$zoomed.Height)), $crop, [System.Drawing.GraphicsUnit]::Pixel)
$pen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(255, 220, 60, 60), 1.0)
for ($gx = 0; $gx -lt $w; $gx += 5) {
  $xg = $gx * $scale
  $g.DrawLine($pen, $xg, 0, $xg, $zoomed.Height - 1)
  $g.DrawString("$($gx+210)", [System.Drawing.SystemFonts]::DefaultFont, [System.Drawing.Brushes]::Yellow, $xg, 0)
}
$zoomed.Save('C:\Users\28446\Documents\Craft Anything\todaycn\app\b1-verify\qa-r13\qa_right_10x.png', [System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose(); $zoomed.Dispose(); $bmp.Dispose(); $src.Dispose()
Write-Output OK
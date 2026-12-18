# 客户区 rail 区域 x 0..380, y 30..200 放大 5x
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$src = [System.Drawing.Image]::FromFile('C:\Users\28446\Documents\Craft Anything\todaycn\app\b1-verify\qa-r13\qa_client_area.png')
$bmp = New-Object System.Drawing.Bitmap $src
$w = 380; $h = 170; $scale = 5
$zoomed = New-Object System.Drawing.Bitmap -ArgumentList ([int]($w*$scale)), ([int]($h*$scale))
$g = [System.Drawing.Graphics]::FromImage($zoomed)
$g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::NearestNeighbor
$crop = New-Object System.Drawing.Rectangle(0, 30, $w, $h)
$g.DrawImage($bmp, (New-Object System.Drawing.Rectangle(0,0,$zoomed.Width,$zoomed.Height)), $crop, [System.Drawing.GraphicsUnit]::Pixel)
$pen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(255, 240, 60, 60), 1.0)
for ($gy = 0; $gy -lt $h; $gy += 20) {
  $yg = $gy * $scale
  $g.DrawLine($pen, 0, $yg, $zoomed.Width - 1, $yg)
  $g.DrawString("y=$($gy+30)", [System.Drawing.SystemFonts]::DefaultFont, [System.Drawing.Brushes]::Yellow, 0, $yg)
}
$g.DrawLine($pen, 0, $zoomed.Height-1, $zoomed.Width-1, $zoomed.Height-1)
$zoomed.Save('C:\Users\28446\Documents\Craft Anything\todaycn\app\b1-verify\qa-r13\qa_rail_5x.png', [System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose(); $zoomed.Dispose(); $bmp.Dispose(); $src.Dispose()
Write-Output OK
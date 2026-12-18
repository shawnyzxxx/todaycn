# rail y 40..100, x 0..380 放大 10x，双轴刻度（x 每10px、y 每10px）
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$src = [System.Drawing.Image]::FromFile('C:\Users\28446\Documents\Craft Anything\todaycn\app\b1-verify\qa-r13\qa_client_area.png')
$bmp = New-Object System.Drawing.Bitmap $src
$w = 380; $h = 60; $scale = 10
$zoomed = New-Object System.Drawing.Bitmap -ArgumentList ([int]($w*$scale)), ([int]($h*$scale))
$g = [System.Drawing.Graphics]::FromImage($zoomed)
$g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::NearestNeighbor
$crop = New-Object System.Drawing.Rectangle(0, 40, $w, $h)
$g.DrawImage($bmp, (New-Object System.Drawing.Rectangle(0,0,$zoomed.Width,$zoomed.Height)), $crop, [System.Drawing.GraphicsUnit]::Pixel)
$pen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(255, 240, 60, 60), 2.0)
for ($gx = 0; $gx -lt $w; $gx += 10) {
  $xg = $gx * $scale
  $g.DrawLine($pen, $xg, 0, $xg, $zoomed.Height - 1)
  $g.DrawString("$gx", [System.Drawing.SystemFonts]::DefaultFont, [System.Drawing.Brushes]::Cyan, $xg, 2)
}
for ($gy = 0; $gy -lt $h; $gy += 10) {
  $yg = $gy * $scale
  $g.DrawLine($pen, 0, $yg, $zoomed.Width - 1, $yg)
  $g.DrawString("y$($gy+40)", [System.Drawing.SystemFonts]::DefaultFont, [System.Drawing.Brushes]::Yellow, 2, $yg)
}
$zoomed.Save('C:\Users\28446\Documents\Craft Anything\todaycn\app\b1-verify\qa-r13\qa_rail_map_10x.png', [System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose(); $zoomed.Dispose(); $bmp.Dispose(); $src.Dispose()
Write-Output OK
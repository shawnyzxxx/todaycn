# 极窄带 y 59..71, x 0..250 放大 20x，每2px一条刻度线带数字标注
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$src = [System.Drawing.Image]::FromFile('C:\Users\28446\Documents\Craft Anything\todaycn\app\b1-verify\qa-r13\qa_client_area.png')
$bmp = New-Object System.Drawing.Bitmap $src
$w = 250; $h = 12; $scale = 20
$zoomed = New-Object System.Drawing.Bitmap -ArgumentList ([int]($w*$scale)), ([int]($h*$scale))
$g = [System.Drawing.Graphics]::FromImage($zoomed)
$g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::NearestNeighbor
$crop = New-Object System.Drawing.Rectangle(0, 59, $w, $h)
$g.DrawImage($bmp, (New-Object System.Drawing.Rectangle(0,0,$zoomed.Width,$zoomed.Height)), $crop, [System.Drawing.GraphicsUnit]::Pixel)
$pen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(255, 240, 60, 60), 2.0)
for ($gx = 0; $gx -lt $w; $gx += 2) {
  $xg = $gx * $scale
  $g.DrawLine($pen, $xg, 0, $xg, $zoomed.Height - 1)
  if ($gx % 10 -eq 0) { $g.DrawString("$gx", [System.Drawing.SystemFonts]::DefaultFont, [System.Drawing.Brushes]::Cyan, $xg, 2) }
}
$zoomed.Save('C:\Users\28446\Documents\Craft Anything\todaycn\app\b1-verify\qa-r13\qa_opband_20x.png', [System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose(); $zoomed.Dispose(); $bmp.Dispose(); $src.Dispose()
Write-Output OK
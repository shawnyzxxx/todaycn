# 客户区操作行区域 y 50..80, x 0..380 放大 12x 带每5px网格
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$src = [System.Drawing.Image]::FromFile('C:\Users\28446\Documents\Craft Anything\todaycn\app\b1-verify\qa-r13\qa_client_area.png')
$bmp = New-Object System.Drawing.Bitmap $src
$w = 380; $h = 30; $scale = 12
$zoomed = New-Object System.Drawing.Bitmap -ArgumentList ([int]($w*$scale)), ([int]($h*$scale))
$g = [System.Drawing.Graphics]::FromImage($zoomed)
$g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::NearestNeighbor
$crop = New-Object System.Drawing.Rectangle(0, 50, $w, $h)
$g.DrawImage($bmp, (New-Object System.Drawing.Rectangle(0,0,$zoomed.Width,$zoomed.Height)), $crop, [System.Drawing.GraphicsUnit]::Pixel)
$pen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(255, 240, 60, 60), 2.0)
for ($gx = 0; $gx -lt $w; $gx += 5) {
  $xg = $gx * $scale
  $g.DrawLine($pen, $xg, 0, $xg, $zoomed.Height - 1)
  if ($gx % 20 -eq 0) { $g.DrawString("$gx", [System.Drawing.SystemFonts]::DefaultFont, [System.Drawing.Brushes]::Yellow, $xg, 0) }
}
$zoomed.Save('C:\Users\28446\Documents\Craft Anything\todaycn\app\b1-verify\qa-r13\qa_oprow_12x.png', [System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose(); $zoomed.Dispose(); $bmp.Dispose(); $src.Dispose()
Write-Output OK
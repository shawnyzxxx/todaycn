# 操作行放大图叠加 5px 网格 + x 刻度标注
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$src = [System.Drawing.Image]::FromFile('C:\Users\28446\Documents\Craft Anything\todaycn\app\b1-verify\qa-r13\qa_seed_window.png')
$bmp = New-Object System.Drawing.Bitmap $src
$w = 340; $h = 18
$scale = 10
$zoomed = New-Object System.Drawing.Bitmap -ArgumentList ([int]($w*$scale)), ([int]($h*$scale))
$g = [System.Drawing.Graphics]::FromImage($zoomed)
$g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::NearestNeighbor
$crop = New-Object System.Drawing.Rectangle(55, 91, $w, $h)
$g.DrawImage($bmp, (New-Object System.Drawing.Rectangle(0,0,$zoomed.Width,$zoomed.Height)), $crop, [System.Drawing.GraphicsUnit]::Pixel)
# 网格：每 5 原始像素一条红线，每 10px 标刻
$pen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(255, 220, 60, 60), 1.0)
for ($gx = 0; $gx -lt $w; $gx += 5) {
  $xg = $gx * $scale
  $g.DrawLine($pen, $xg, 0, $xg, $zoomed.Height - 1)
  $g.DrawString("$gx", [System.Drawing.SystemFonts]::DefaultFont, [System.Drawing.Brushes]::Yellow, $xg, 0)
}
$g.DrawLine($pen, 0, $zoomed.Height - 1, $zoomed.Width - 1, $zoomed.Height - 1)
$zoomed.Save('C:\Users\28446\Documents\Craft Anything\todaycn\app\b1-verify\qa-r13\qa_ops_grid10x.png', [System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose(); $zoomed.Dispose(); $bmp.Dispose(); $src.Dispose()
Write-Output OK
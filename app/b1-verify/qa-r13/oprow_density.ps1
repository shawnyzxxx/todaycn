# 裁剪操作行 y 88..110, x 55..385 放大 6x，并同时输出每 5px 一格的文字像素直方图
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$src = [System.Drawing.Image]::FromFile('C:\Users\28446\Documents\Craft Anything\todaycn\app\b1-verify\qa-r13\qa_seed_window.png')
$bmp = New-Object System.Drawing.Bitmap $src
$w = 330; $h = 22
$zoomed = New-Object System.Drawing.Bitmap -ArgumentList ([int]($w*6)), ([int]($h*6))
$g = [System.Drawing.Graphics]::FromImage($zoomed)
$g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::NearestNeighbor
$crop = New-Object System.Drawing.Rectangle(55, 88, $w, $h)
$g.DrawImage($bmp, (New-Object System.Drawing.Rectangle(0,0,$zoomed.Width,$zoomed.Height)), $crop, [System.Drawing.GraphicsUnit]::Pixel)
$zoomed.Save('C:\Users\28446\Documents\Craft Anything\todaycn\app\b1-verify\qa-r13\qa_oprow_strip_6x.png', [System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose(); $zoomed.Dispose()

# 像素直方图：统计每列灰/暗像素数（文字密度），用于确定按钮区间
$hist = @{}
for ($y = 88; $y -lt 110; $y++) {
  for ($x = 60; $x -lt 380; $x++) {
    $px = $bmp.GetPixel($x, $y)
    $lum = 0.299*$px.R + 0.587*$px.G + 0.114*$px.B
    if ($lum -lt 160) { if (-not $hist.ContainsKey($x)) { $hist[$x]=0 }; $hist[$x]++ }
  }
}
$out = ""
for ($x = 60; $x -lt 380; $x++) {
  $c = if ($hist.ContainsKey($x)) { $hist[$x] } else { 0 }
  $sym = if ($c -eq 0) { '.' } elseif ($c -le 4) { ':' } elseif ($c -le 8) { '+' } else { '#' }
  $out += $sym
}
Write-Output "DENSITY(x=60..379, y=88..109):"
Write-Output $out
$bmp.Dispose(); $src.Dispose()
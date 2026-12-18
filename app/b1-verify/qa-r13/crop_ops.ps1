# 裁剪用户气泡区域并放大 3x，供目视定位按钮
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$src = [System.Drawing.Image]::FromFile('C:\Users\28446\Documents\Craft Anything\todaycn\app\b1-verify\qa-r13\qa_seed_window.png')
# 用户气泡大概率在窗口左上 x 10..360, y 55..150（rail 内第一条消息）
$crop = New-Object System.Drawing.Rectangle(0, 40, 400, 160)
$bmp = New-Object System.Drawing.Bitmap $src
$zoomed = New-Object System.Drawing.Bitmap -ArgumentList ([int](400*3), [int](160*3))
$g = [System.Drawing.Graphics]::FromImage($zoomed)
$g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::NearestNeighbor
$g.DrawImage($bmp, (New-Object System.Drawing.Rectangle(0,0,$zoomed.Width,$zoomed.Height)), $crop, [System.Drawing.GraphicsUnit]::Pixel)
$zoomed.Save('C:\Users\28446\Documents\Craft Anything\todaycn\app\b1-verify\qa-r13\qa_bubble_ops_3x.png', [System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose(); $zoomed.Dispose(); $bmp.Dispose(); $src.Dispose()
Write-Output OK
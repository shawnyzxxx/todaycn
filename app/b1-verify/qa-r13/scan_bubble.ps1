# 定位用户气泡 bbox（颜色 C_BUBBLE_MINE #e3f0ff ≈ 227,240,255）与操作行灰色文字精确范围
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$bmp = New-Object System.Drawing.Bitmap('C:\Users\28446\Documents\Craft Anything\todaycn\app\b1-verify\qa-r13\qa_seed_window.png')

# 1) 气泡 bbox
$minX=9999; $minY=9999; $maxX=-1; $maxY=-1
for ($y = 40; $y -lt 200; $y++) {
  for ($x = 0; $x -lt 380; $x++) {
    $px = $bmp.GetPixel($x, $y)
    if ([math]::Abs($px.R-227) -lt 10 -and [math]::Abs($px.G-240) -lt 10 -and [math]::Abs($px.B-255) -lt 10) {
      if ($x -lt $minX) { $minX=$x }; if ($x -gt $maxX) { $maxX=$x }
      if ($y -lt $minY) { $minY=$y }; if ($y -gt $maxY) { $maxY=$y }
    }
  }
}
Write-Output "BUBBLE_BBOX x=$minX..$maxX y=$minY..$maxY"

# 2) 在气泡底部区域扫描灰色文字（操作行 y 范围 maxY-20..maxY）
$gminX=9999; $gmaxX=-1; $gmaxY=-1; $rows=@{}
for ($y = [Math]::Max($minY, $maxY-22); $y -le $maxY; $y++) {
  for ($x = $minX; $x -le $maxX; $x++) {
    $px = $bmp.GetPixel($x, $y)
    if ([math]::Abs($px.R - 0x86) -lt 16 -and [math]::Abs($px.G - 0x86) -lt 16 -and [math]::Abs($px.B - 0x8b) -lt 16) {
      if ($x -lt $gminX) { $gminX=$x }; if ($x -gt $gmaxX) { $gmaxX=$x }
      if ($y -gt $gmaxY) { $gmaxY=$y }
      if (-not $rows.ContainsKey($y)) { $rows[$y]=@() }
      $rows[$y] += $x
    }
  }
}
Write-Output "OP_GRAY_BBOX x=$gminX..$gmaxX y=..$gmaxY"
# 按行输出灰色 x 分布
foreach ($y in ($rows.Keys | Sort-Object)) {
  Write-Output ("Y=$y X=" + ($rows[$y] -join ','))
}
$bmp.Dispose()
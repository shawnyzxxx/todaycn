# 在客户区截图 qa_client_area.png 上重新扫描气泡按钮（客户区坐标=点击坐标）
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$bmp = New-Object System.Drawing.Bitmap('C:\Users\28446\Documents\Craft Anything\todaycn\app\b1-verify\qa-r13\qa_client_area.png')
# 气泡 bbox（C_BUBBLE_MINE #e3f0ff）
$minX=9999; $minY=9999; $maxX=-1; $maxY=-1
for ($y = 40; $y -lt 300; $y++) {
  for ($x = 0; $x -lt 380; $x++) {
    $px = $bmp.GetPixel($x, $y)
    if ([math]::Abs($px.R-227) -lt 10 -and [math]::Abs($px.G-240) -lt 10 -and [math]::Abs($px.B-255) -lt 10) {
      if ($x -lt $minX) { $minX=$x }; if ($x -gt $maxX) { $maxX=$x }
      if ($y -lt $minY) { $minY=$y }; if ($y -gt $maxY) { $maxY=$y }
    }
  }
}
Write-Output "CLIENT_BUBBLE_BBOX x=$minX..$maxX y=$minY..$maxY"
# 操作行灰色文字（C_MUTED）紧凑密度图
$cols = @{}
for ($y = $minY; $y -le $maxY; $y++) {
  for ($x = $minX; $x -le $maxX; $x++) {
    $px = $bmp.GetPixel($x, $y)
    if ([math]::Abs($px.R-0x86) -lt 14 -and [math]::Abs($px.G-0x86) -lt 14 -and [math]::Abs($px.B-0x8b) -lt 14) {
      if (-not $cols.ContainsKey($x)) { $cols[$x]=0 }; $cols[$x]++
    }
  }
}
$line=""
for ($x = $minX; $x -le $maxX; $x++) {
  $c = if ($cols.ContainsKey($x)) { $cols[$x] } else { 0 }
  $line += if ($c -eq 0) { '.' } elseif ($c -le 3) { ':' } elseif ($c -le 7) { '+' } else { '#' }
}
Write-Output "MUTED(x=$minX..$maxX, y=$minY..$maxY):"
Write-Output $line
# 行分布（每行命中数 → 找操作行 y 中心）
$yrows = @{}
foreach ($y in ($minY..$maxY)) {
  $cnt = 0
  for ($x = $minX; $x -le $maxX; $x++) { if ($cols.ContainsKey($x)) {} }
}
for ($y = $minY; $y -le $maxY; $y++) {
  $cnt = 0
  for ($x = $minX; $x -le $maxX; $x++) {
    $px = $bmp.GetPixel($x, $y)
    if ([math]::Abs($px.R-0x86) -lt 14 -and [math]::Abs($px.G-0x86) -lt 14 -and [math]::Abs($px.B-0x8b) -lt 14) { $cnt++ }
  }
  if ($cnt -gt 0) { Write-Output ("OP_Y y=$y cnt=$cnt") }
}
$bmp.Dispose()
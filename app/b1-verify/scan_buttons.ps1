# 像素扫描：从截图定位用户气泡内操作按钮的精确坐标
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

$imgPath = 'C:\Users\28446\Documents\Craft Anything\todaycn\app\b1-verify\b1_00_initial.png'
$bmp = New-Object System.Drawing.Bitmap($imgPath)
Write-Output "IMAGE W=$($bmp.Width) H=$($bmp.Height)"

# 1) 扫描用户气泡 (C_BUBBLE_MINE #e3f0ff ≈ 227,240,255)
$bMinX = 9999; $bMinY = 9999; $bMaxX = -1; $bMaxY = -1
for ($y = 0; $y -lt [Math]::Min(400, $bmp.Height); $y++) {
  for ($x = 0; $x -lt 380; $x++) {
    $px = $bmp.GetPixel($x, $y)
    if ([math]::Abs($px.R-227) -le 12 -and [math]::Abs($px.G-240) -le 12 -and [math]::Abs($px.B-255) -le 12) {
      if ($x -lt $bMinX) { $bMinX = $x }; if ($x -gt $bMaxX) { $bMaxX = $x }
      if ($y -lt $bMinY) { $bMinY = $y }; if ($y -gt $bMaxY) { $bMaxY = $y }
    }
  }
}
Write-Output "BUBBLE_BBOX x=$bMinX..$bMaxX y=$bMinY..$bMaxY w=$($bMaxX-$bMinX) h=$($bMaxY-$bMinY)"

# 2) 在气泡底部区域 (bMaxY-30..bMaxY) 扫描灰色操作文字 (C_MUTED #86868b)
$rows = @{}
for ($y = [Math]::Max($bMinY, $bMaxY - 30); $y -le $bMaxY; $y++) {
  for ($x = $bMinX; $x -le $bMaxX; $x++) {
    $px = $bmp.GetPixel($x, $y)
    # C_MUTED = 134,134,139，容差 ±18
    if ([math]::Abs($px.R-134) -le 18 -and [math]::Abs($px.G-134) -le 18 -and [math]::Abs($px.B-139) -le 18) {
      if (-not $rows.ContainsKey($y)) { $rows[$y] = @{} }
      $rows[$y][$x] = $px
    }
  }
}

Write-Output "`n=== 灰色像素行分布 ==="
foreach ($y in ($rows.Keys | Sort-Object)) {
  $xs = ($rows[$y].Keys | Sort-Object)
  # 合并连续像素为区间
  $ranges = @()
  $start = $xs[0]; $prev = $xs[0]
  for ($i = 1; $i -lt $xs.Count; $i++) {
    if ($xs[$i] - $prev -gt 3) {
      $ranges += "[$start..$prev] ($($prev-$start+1)px)"
      $start = $xs[$i]
    }
    $prev = $xs[$i]
  }
  $ranges += "[$start..$prev] ($($prev-$start+1)px)"
  Write-Output ("Y=$y : " + ($ranges -join '  '))
}

# 3) 按区间推断按钮 x 中心
Write-Output "`n=== 按钮中心坐标推测 ==="
$btns = @('复制', '重发', '赞', '踩', '删除')
# 选取灰色像素最多的那个 y 行
$bestY = ($rows.Keys | Sort-Object { $rows[$_].Count } -Descending | Select-Object -First 1)
$bestRow = $rows[$bestY]
$xsSorted = $bestRow.Keys | Sort-Object

# 合并连续像素
$clusters = @()
$cs = $xsSorted[0]; $ce = $xsSorted[0]
for ($i = 1; $i -lt $xsSorted.Count; $i++) {
  if ($xsSorted[$i] - $ce -le 4) { $ce = $xsSorted[$i] }
  else { $clusters += @{start=$cs; end=$ce; mid=[Math]::Round(($cs+$ce)/2)}; $cs = $xsSorted[$i]; $ce = $xsSorted[$i] }
}
$clusters += @{start=$cs; end=$ce; mid=[Math]::Round(($cs+$ce)/2)}

Write-Output "Best row: Y=$bestY, $(($clusters | Measure-Object).Count) clusters"
for ($i = 0; $i -lt $clusters.Count; $i++) {
  $c = $clusters[$i]
  $name = if ($i -lt $btns.Count) { $btns[$i] } else { "?" }
  Write-Output "  BTN[$i] $name : x=$($c.mid) (range $($c.start)..$($c.end))  client_y=$bestY"
}

$bmp.Dispose()
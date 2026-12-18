# 像素差异分析：对比 seed / like1 / dislike2 截图
Add-Type -AssemblyName System.Drawing

$dir = 'C:\Users\28446\Documents\Craft Anything\todaycn\app\b1-verify'

function Analyze-Bubble($path) {
  $bmp = [System.Drawing.Bitmap]::FromFile($path)
  Write-Output "FILE: $(Split-Path $path -Leaf) SIZE: $($bmp.Width)x$($bmp.Height)"

  # 1) 找用户气泡 (C_BUBBLE_MINE #e3f0ff)
  $bMinX=9999; $bMinY=9999; $bMaxX=-1; $bMaxY=-1
  for ($y=0; $y -lt 400; $y++) {
    for ($x=0; $x -lt 380; $x++) {
      $px = $bmp.GetPixel($x,$y)
      if ([math]::Abs($px.R-227) -le 12 -and [math]::Abs($px.G-240) -le 12 -and [math]::Abs($px.B-255) -le 12) {
        if ($x -lt $bMinX) { $bMinX=$x }; if ($x -gt $bMaxX) { $bMaxX=$x }
        if ($y -lt $bMinY) { $bMinY=$y }; if ($y -gt $bMaxY) { $bMaxY=$y }
      }
    }
  }
  Write-Output "  BUBBLE_BBOX: x=$bMinX..$bMaxX y=$bMinY..$bMaxY w=$($bMaxX-$bMinX) h=$($bMaxY-$bMinY)"

  # 2) 在气泡底部区域找灰色文字（操作行，C_MUTED #86868b）
  $opY = -1; $opXs = @()
  for ($y = [Math]::Max($bMinY, $bMaxY-25); $y -le $bMaxY; $y++) {
    $rowXs = @()
    for ($x = $bMinX; $x -le $bMaxX; $x++) {
      $px = $bmp.GetPixel($x,$y)
      if ([math]::Abs($px.R-134) -le 18 -and [math]::Abs($px.G-134) -le 18 -and [math]::Abs($px.B-139) -le 18) {
        $rowXs += $x
      }
    }
    if ($rowXs.Count -gt $opXs.Count) { $opY = $y; $opXs = $rowXs }
  }
  
  # 聚类分析按钮
  $clusters = @()
  if ($opXs.Count -gt 0) {
    $cs = $opXs[0]; $ce = $opXs[0]
    for ($i=1; $i -lt $opXs.Count; $i++) {
      if ($opXs[$i] - $ce -le 4) { $ce = $opXs[$i] }
      else { $clusters += @{s=$cs; e=$ce; mid=[Math]::Round(($cs+$ce)/2)}; $cs=$opXs[$i]; $ce=$opXs[$i] }
    }
    $clusters += @{s=$cs; e=$ce; mid=[Math]::Round(($cs+$ce)/2)}
  }
  
  $btnNames = @('复制', '重发', '赞', '踩', '删除')
  Write-Output "  OP_ROW: y=$opY clusters=$($clusters.Count)"
  for ($i=0; $i -lt [Math]::Min($clusters.Count, 5); $i++) {
    $c = $clusters[$i]
    # 读取该区域的文字像素判断文本
    $name = $btnNames[$i]
    Write-Output "    [$i] $name : x=$($c.mid) range=$($c.s)..$($c.e)"
  }
  
  $bmp.Dispose()
}

Write-Output "=== SEED (like=0) ==="
Analyze-Bubble (Join-Path $dir 'b1_final_seed.png')

Write-Output "`n=== LIKE=1 ==="
Analyze-Bubble (Join-Path $dir 'b1_final_like1.png')

Write-Output "`n=== DISLIKE=2 ==="
Analyze-Bubble (Join-Path $dir 'b1_final_dislike2.png')
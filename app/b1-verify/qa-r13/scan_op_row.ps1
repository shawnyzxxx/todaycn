# 扫描用户气泡操作行：找 C_MUTED(0x86868b) 灰色文字像素的列分布，输出文字簇位置
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$bmp = New-Object System.Drawing.Bitmap('C:\Users\28446\Documents\Craft Anything\todaycn\app\b1-verify\qa-r13\qa_seed_window.png')
# 扫描窗口内 y 60..115（操作行区域），x 0..360（rail 内）
$rows = @{}
for ($y = 60; $y -lt 115; $y++) {
  for ($x = 0; $x -lt 360; $x++) {
    $px = $bmp.GetPixel($x, $y)
    # 接近 C_MUTED 灰，且不是纯白/浅蓝底
    if ([math]::Abs($px.R - 0x86) -lt 14 -and [math]::Abs($px.G - 0x86) -lt 14 -and [math]::Abs($px.B - 0x8b) -lt 14) {
      if (-not $rows.ContainsKey($x)) { $rows[$x] = 0 }
      $rows[$x]++
    }
  }
}
# 输出每列命中数（仅 >0）
$cols = $rows.GetEnumerator() | Sort-Object Name | ForEach-Object { "$($_.Name):$($_.Value)" }
Write-Output ("COLUMNS: " + ($cols -join ' '))
# 相邻列合并为文字簇
$xs = ($rows.Keys | Sort-Object)
$clusters = @()
$cur = $null
foreach ($x in $xs) {
  if ($null -eq $cur) { $cur = @($x, $x) }
  elseif ($x -le $cur[1] + 3) { $cur[1] = $x }
  else { $clusters += ,@($cur[0], $cur[1]); $cur = @($x, $x) }
}
if ($null -ne $cur) { $clusters += ,@($cur[0], $cur[1]) }
Write-Output ("CLUSTERS: " + (($clusters | ForEach-Object { "$($_[0])-$($_[1])" }) -join '  '))
$bmp.Dispose()
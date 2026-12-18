# 打印 y=94,95,96 行的颜色序列，确定按钮文字与右侧内容的真实情况
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$bmp = New-Object System.Drawing.Bitmap('C:\Users\28446\Documents\Craft Anything\todaycn\app\b1-verify\qa-r13\qa_seed_window.png')
foreach ($y in @(94,95,96,97,98)) {
  $sb = New-Object System.Text.StringBuilder
  for ($x = 60; $x -lt 380; $x++) {
    $px = $bmp.GetPixel($x, $y)
    $lum = 0.299*$px.R + 0.587*$px.G + 0.114*$px.B
    if ($lum -lt 130) { [void]$sb.Append('#') }
    elseif ($lum -lt 200) { [void]$sb.Append('+') }
    elseif ($lum -lt 245) { [void]$sb.Append('.') }
    else { [void]$sb.Append(' ') }
  }
  Write-Output "Y=$y [$sb]"
}
$bmp.Dispose()
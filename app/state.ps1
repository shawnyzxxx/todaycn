$out = 'C:\Users\28446\Documents\Craft Anything\todaycn\app\state.txt'
$app = 'C:\Users\28446\Documents\Craft Anything\todaycn\app'
$lines = @()
$lines += '=== state ==='
$targets = @(
  "$app\target",
  "$app\target\debug\todaycn.exe",
  "$app\target\release\todaycn.exe",
  'C:\Users\28446\round-121-glass.png',
  "$app\shots\out.png",
  "$app\shots\round-6-glass.png",
  "$app\src\main.rs",
  "$app\build_out.txt"
)
foreach ($p in $targets) {
  if (Test-Path $p) {
    $i = Get-Item $p
    $lines += ('EXIST ' + $p + ' | ' + $i.Length + ' | ' + $i.LastWriteTime.ToString('yyyy-MM-dd HH:mm:ss'))
  } else {
    $lines += ('MISS  ' + $p)
  }
}
Add-Type -AssemblyName System.Drawing
$coords = @(
  @(60,60), @(60,400), @(60,700),
  @(300,700), @(600,400), @(900,700),
  @(1190,700), @(60,790), @(1100,760)
)
foreach ($img in @('C:\Users\28446\round-121-glass.png', "$app\shots\out.png")) {
  if (Test-Path $img) {
    try {
      $b = New-Object System.Drawing.Bitmap($img)
      $lines += ('IMG ' + $img + ' = ' + $b.Width + 'x' + $b.Height)
      foreach ($pt in $coords) {
        $x = $pt[0]
        $y = $pt[1]
        if ($x -lt $b.Width -and $y -lt $b.Height) {
          $c = $b.GetPixel($x, $y)
          $g = [int](0.299 * $c.R + 0.587 * $c.G + 0.114 * $c.B)
          $lines += ('  px ' + $x + ',' + $y + ' R' + $c.R + ' G' + $c.G + ' B' + $c.B + ' gray ' + $g)
        }
      }
      $b.Dispose()
    } catch {
      $lines += ('IMGERR ' + $img + ' ' + $_.Exception.Message)
    }
  }
}
$lines += '=== end ==='
$lines | Set-Content -Path $out -Encoding ASCII

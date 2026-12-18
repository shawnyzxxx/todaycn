$src = 'C:\Users\28446\Documents\Craft Anything\todaycn\app\src\main.rs'
$out = 'C:\Users\28446\Documents\Craft Anything\todaycn\app\scan_lines.txt'
$pats = @('paint_bg','rect_filled','lerp3','sky_at','fn mix')
$lines = Get-Content -LiteralPath $src
$res = @()
for ($i = 0; $i -lt $lines.Count; $i++) {
  foreach ($p in $pats) {
    if ($lines[$i].Contains($p)) {
      $res += ("{0}|{1}" -f ($i + 1), $lines[$i].Trim())
      break
    }
  }
}
$res | Out-File -LiteralPath $out -Encoding utf8
Write-Output ("done " + $res.Count)

$root = 'C:\Users\28446\Documents\Craft Anything\todaycn\app'
$pat = @('schedule','last_fired','tick','fired','定时','到点了','每天','estimated','self-designed')
$out = Join-Path $root 'g3.txt'
$lines = New-Object System.Collections.Generic.List[string]
foreach ($f in @('src\main.rs','MECHANICS.md','mechanics.json')) {
  $lines.Add('=== ' + $f + ' ===')
  $p = Join-Path $root $f
  $hits = Select-String -Path $p -Pattern $pat -SimpleMatch
  $lines.Add('HITS ' + $hits.Count)
  foreach ($h in $hits) { $lines.Add($h.LineNumber.ToString() + ': ' + $h.Line) }
  $lines.Add('')
}
$lines | Out-File -FilePath $out -Encoding utf8
Write-Output ('WROTE ' + $out)

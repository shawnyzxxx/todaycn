$ErrorActionPreference='Stop'
$t = Get-Content -Raw mechanics.json
$j = $t | ConvertFrom-Json
$out = New-Object System.Collections.Generic.List[string]
$tops = $j.PSObject.Properties.Name
$out.Add('TOPKEYS=' + ($tops -join ','))
foreach ($k in $tops) {
  $v = $j.$k
  if ($v -is [System.Array]) { $out.Add('TOP ' + $k + ' ARRAY len=' + $v.Count) }
  else { $out.Add('TOP ' + $k + ' OBJ props=' + (($v.PSObject.Properties.Name) -join ',')) }
}
$out | Set-Content -Encoding ASCII k.txt
'done' | Add-Content -Encoding ASCII k.txt

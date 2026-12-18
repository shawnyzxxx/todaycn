$ErrorActionPreference = 'Stop'
try {
  $p = 'C:\Users\28446\Documents\Craft Anything\todaycn\app\mechanics.json'
  $t = [System.IO.File]::ReadAllText($p)
  $j = ConvertFrom-Json $t
  $lines = New-Object System.Collections.Generic.List[string]
  $i = 0
  foreach ($e in $j.values) {
    $i++
    $names = $e.PSObject.Properties.Name
    $hasSource = $names -contains 'source'
    $hasEst = $names -contains 'estimated'
    if ((-not $hasSource) -and (-not $hasEst)) {
      $lines.Add("GAP line $i name=$($e.name) group=$($e.group) value=$($e.value) keys=$($names -join '/')")
    }
  }
  $lines.Add("--- total values: $i")
  $lines.Add("RESULT: DONE")
  $dir = 'C:\Users\28446\Documents\Craft Anything\todaycn\app\shots'
  if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir | Out-Null }
  [System.IO.File]::WriteAllText((Join-Path $dir 'findgap.txt'), ($lines -join "`r`n"), (New-Object System.Text.UTF8Encoding($false)))
  Write-Output 'RESULT: DONE'
} catch {
  Write-Output ('RESULT: ERROR ' + $_.Exception.Message)
  exit 1
}

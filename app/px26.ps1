$log = 'shots\px26.txt'
Set-Content -Path $log -Value 'START'
try {
  Add-Content $log ('PS ' + $PSVersionTable.PSVersion.ToString())
  Add-Type -AssemblyName System.Drawing
  Add-Content $log 'ASSEMBLY_OK'
  $bmp = New-Object System.Drawing.Bitmap('C:\Users\28446\tmp_out.png')
  Add-Content $log ('SIZE ' + $bmp.Width + 'x' + $bmp.Height)
  foreach ($p in @((200,10),(400,70),(200,70))) {
    $c = $bmp.GetPixel($p[0], $p[1])
    Add-Content $log ('PT ' + $p[0] + ',' + $p[1] + ' R=' + $c.R + ' G=' + $c.G + ' B=' + $c.B)
  }
  $bmp.Dispose()
  Add-Content $log 'DONE'
} catch {
  Add-Content $log ('ERR ' + $_.Exception.Message)
}

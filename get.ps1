param(
  [Parameter(Mandatory=$true)][string]$Server,
  [Parameter(Mandatory=$true)][string]$Name,
  [int]$Port = 8080,
  [string]$OutDir = "."
)
function Read-Line($stream) {
  $bytes = New-Object System.Collections.Generic.List[byte]
  while ($true) {
    $b = $stream.ReadByte()
    if ($b -lt 0) { break }
    if ($b -eq 10) { break }
    if ($b -ne 13) { $bytes.Add([byte]$b) }
  }
  return [System.Text.Encoding]::UTF8.GetString($bytes.ToArray())
}
$client = [System.Net.Sockets.TcpClient]::new()
$client.Connect($Server, $Port)
$stream = $client.GetStream()
$head = [System.Text.Encoding]::UTF8.GetBytes("GET $Name`n")
$stream.Write($head, 0, $head.Length)
$stream.Flush()
$resp  = Read-Line $stream
$parts = $resp.Split(" ")
if ($parts[0] -ne "OK") {
  Write-Host "Loi: may A khong co file '$Name'"
  $stream.Close(); $client.Close(); return
}
$size    = [int64]$parts[1]
$outPath = Join-Path $OutDir $Name
$fs      = [System.IO.File]::Create($outPath)
$buf     = New-Object byte[] 65536
$remaining = $size
while ($remaining -gt 0) {
  $toRead = [Math]::Min($buf.Length, $remaining)
  $n = $stream.Read($buf, 0, $toRead)
  if ($n -le 0) { break }
  $fs.Write($buf, 0, $n)
  $remaining -= $n
}
$fs.Close(); $stream.Close(); $client.Close()
Write-Host "Da tai '$Name' ($size bytes) -> $outPath"

param(
  [Parameter(Mandatory=$true)][string]$Server,
  [Parameter(Mandatory=$true)][string]$File,
  [int]$Port = 8080
)
$path  = (Resolve-Path $File).Path
$name  = [System.IO.Path]::GetFileName($path)
$bytes = [System.IO.File]::ReadAllBytes($path)
$client = [System.Net.Sockets.TcpClient]::new()
$client.Connect($Server, $Port)
$stream = $client.GetStream()
$head = [System.Text.Encoding]::UTF8.GetBytes("PUT $name $($bytes.Length)`n")
$stream.Write($head, 0, $head.Length)
$stream.Write($bytes, 0, $bytes.Length)
$stream.Flush()
$stream.Close(); $client.Close()
Write-Host "Da gui '$name' ($($bytes.Length) bytes) toi ${Server}:${Port}"

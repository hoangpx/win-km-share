param(
  [int]$Port = 8080,
  [string]$SaveDir = "$env:USERPROFILE\Downloads\transfer"
)
if (!(Test-Path $SaveDir)) { New-Item -ItemType Directory -Path $SaveDir -Force | Out-Null }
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
$listener = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Any, $Port)
$listener.Start()
Write-Host "Dang lang nghe tren port $Port  (Ctrl+C de dung)"
Write-Host "Thu muc luu file: $SaveDir"
Write-Host "IP cua may nay (dua cho may B):"
Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue |
  Where-Object { $_.IPAddress -ne "127.0.0.1" } |
  ForEach-Object { Write-Host ("  " + $_.IPAddress) }
try {
  while ($true) {
    $client = $listener.AcceptTcpClient()
    $stream = $client.GetStream()
    try {
      $header = Read-Line $stream
      $parts  = $header.Split(" ")
      $cmd    = $parts[0]
      if ($cmd -eq "PUT") {
        $name = $parts[1]
        $size = [int64]$parts[2]
        $path = Join-Path $SaveDir $name
        $fs   = [System.IO.File]::Create($path)
        $buf  = New-Object byte[] 65536
        $remaining = $size
        while ($remaining -gt 0) {
          $toRead = [Math]::Min($buf.Length, $remaining)
          $n = $stream.Read($buf, 0, $toRead)
          if ($n -le 0) { break }
          $fs.Write($buf, 0, $n)
          $remaining -= $n
        }
        $fs.Close()
        Write-Host "[PUT] Da nhan: $name ($size bytes) -> $path"
      }
      elseif ($cmd -eq "GET") {
        $name = $parts[1]
        $path = Join-Path $SaveDir $name
        if (Test-Path $path) {
          $bytes = [System.IO.File]::ReadAllBytes($path)
          $head  = [System.Text.Encoding]::UTF8.GetBytes("OK " + $bytes.Length + "`n")
          $stream.Write($head, 0, $head.Length)
          $stream.Write($bytes, 0, $bytes.Length)
          $stream.Flush()
          Write-Host "[GET] Da gui: $name ($($bytes.Length) bytes)"
        } else {
          $head = [System.Text.Encoding]::UTF8.GetBytes("ERR 0`n")
          $stream.Write($head, 0, $head.Length)
          $stream.Flush()
          Write-Host "[GET] Khong tim thay: $name"
        }
      }
      else {
        Write-Host "Lenh la: $header"
      }
    } catch {
      Write-Host "Loi khi xu ly ket noi: $_"
    } finally {
      $stream.Close(); $client.Close()
    }
  }
} finally {
  $listener.Stop()
}

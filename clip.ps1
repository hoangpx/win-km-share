param(
  [switch]$Listen,          # tren MAY A (listener)
  [string]$Server,          # tren MAY B: IP cua may A
  [int]$Port = 8091,        # port rieng cho clipboard (khac 8090 cua chuot/ban phim)
  [int]$PollMs = 400
)

# Dong bo clipboard TEXT giua 2 may. Script doc lap, khong dinh toi edge scripts.
# May A: powershell -ExecutionPolicy Bypass -File clip.ps1 -Listen
# May B: powershell -ExecutionPolicy Bypass -File clip.ps1 -Server <IP-A>

if (-not $Listen -and [string]::IsNullOrEmpty($Server)) {
  Write-Host "Dung: -Listen (may A)  HOAC  -Server <IP-A> (may B)"
  return
}

if ($Listen) {
  $listener = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Any, $Port)
  $listener.Start()
  Write-Host "Clipboard sync (MAY A) lang nghe port $Port. IP may nay:"
  Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue |
    Where-Object { $_.IPAddress -ne "127.0.0.1" } |
    ForEach-Object { Write-Host ("  " + $_.IPAddress) }
  Write-Host "Cho may B ket noi..."
  $client = $listener.AcceptTcpClient()
} else {
  $client = [System.Net.Sockets.TcpClient]::new()
  $client.Connect($Server, $Port)
  Write-Host "Clipboard sync (MAY B) da ket noi ${Server}:${Port}"
}
$client.NoDelay = $true
$stream = $client.GetStream()
$reader = New-Object System.IO.StreamReader($stream, [System.Text.Encoding]::ASCII)
$writer = New-Object System.IO.StreamWriter($stream, [System.Text.Encoding]::ASCII)
$writer.AutoFlush = $true

# Khoi tao = clipboard hien tai -> khong phat tan cai da co san luc moi chay
$lastClip = Get-Clipboard -Raw
Write-Host "Dang dong bo clipboard (text). Copy o may nay se dan duoc o may kia. Ctrl+C de dung."

try {
  while ($true) {
    # 1) Nhan tu may kia
    while ($stream.DataAvailable) {
      $line = $reader.ReadLine()
      if ($null -eq $line) { break }
      if ($line.StartsWith("CLIP ")) {
        $text = [System.Text.Encoding]::UTF8.GetString([System.Convert]::FromBase64String($line.Substring(5)))
        Set-Clipboard -Value $text
        $lastClip = $text
        Write-Host ("[<- nhan] " + $text.Length + " ky tu")
      }
    }
    # 2) Clipboard local co doi khong -> gui di
    $cur = Get-Clipboard -Raw
    if ($null -ne $cur -and $cur.Length -gt 0 -and $cur -ne $lastClip) {
      $b64 = [System.Convert]::ToBase64String([System.Text.Encoding]::UTF8.GetBytes($cur))
      $writer.WriteLine("CLIP " + $b64)
      $lastClip = $cur
      Write-Host ("[-> gui] " + $cur.Length + " ky tu")
    }
    Start-Sleep -Milliseconds $PollMs
  }
} finally {
  $reader.Close(); $writer.Close(); $client.Close()
  if ($Listen) { $listener.Stop() }
}

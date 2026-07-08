param(
  [switch]$Listen,          # tren MAY A (listener)
  [string]$Server,          # tren MAY B: IP cua may A
  [int]$Port = 8091,        # port rieng cho clipboard
  [int]$PollMs = 400
)

# Dong bo clipboard TEXT + FILE giua 2 may. Script doc lap.
# May A: powershell -ExecutionPolicy Bypass -File clip.ps1 -Listen
# May B: powershell -ExecutionPolicy Bypass -File clip.ps1 -Server <IP-A>

Add-Type -AssemblyName System.Windows.Forms

if ([System.Threading.Thread]::CurrentThread.GetApartmentState() -ne 'STA') {
  Write-Host "CANH BAO: khong phai STA -> clipboard co the loi. Chay bang 'powershell' (khong phai pwsh)."
}

if (-not $Listen -and [string]::IsNullOrEmpty($Server)) {
  Write-Host "Dung: -Listen (may A)  HOAC  -Server <IP-A> (may B)"
  return
}

# --- I/O nhi phan an toan ---
function Read-Line($stream) {
  $bytes = New-Object System.Collections.Generic.List[byte]
  while ($true) {
    $b = $stream.ReadByte()
    if ($b -lt 0) { return $null }          # ket noi dong
    if ($b -eq 10) { break }
    if ($b -ne 13) { $bytes.Add([byte]$b) }
  }
  return [System.Text.Encoding]::ASCII.GetString($bytes.ToArray())
}
function Read-Exact($stream, [int]$n) {
  $buf = New-Object byte[] $n
  $off = 0
  while ($off -lt $n) {
    $r = $stream.Read($buf, $off, $n - $off)
    if ($r -le 0) { throw "ket noi dong giua chung khi doc payload" }
    $off += $r
  }
  return $buf
}
function Send-Header($stream, $text) {
  $b = [System.Text.Encoding]::ASCII.GetBytes($text + "`n")
  $stream.Write($b, 0, $b.Length)
}

# --- clipboard helpers ---
function Get-FilePaths {
  # tra ve mang duong dan file (chi file, bo qua thu muc) neu clipboard dang la file drop list
  try {
    if ([System.Windows.Forms.Clipboard]::ContainsFileDropList()) {
      $col = [System.Windows.Forms.Clipboard]::GetFileDropList()
      return @($col | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf })
    }
  } catch {}
  return @()
}
function File-Sig($paths) {
  ($paths | ForEach-Object { $fi = Get-Item -LiteralPath $_; "$($fi.Name):$($fi.Length)" } | Sort-Object) -join "|"
}
function Get-CurrentSig {
  $paths = Get-FilePaths
  if ($paths.Count -gt 0) { return "F:" + (File-Sig $paths) }
  try {
    if ([System.Windows.Forms.Clipboard]::ContainsText()) {
      $t = [System.Windows.Forms.Clipboard]::GetText()
      if (-not [string]::IsNullOrEmpty($t)) { return "T:" + $t }
    }
  } catch {}
  return $null
}

function Send-Files($stream, $paths) {
  Send-Header $stream ("FBEGIN " + $paths.Count)
  foreach ($p in $paths) {
    $fi    = Get-Item -LiteralPath $p
    $nameB = [System.Convert]::ToBase64String([System.Text.Encoding]::UTF8.GetBytes($fi.Name))
    $bytes = [System.IO.File]::ReadAllBytes($p)
    Send-Header $stream ("F " + $nameB + " " + $bytes.Length)
    $stream.Write($bytes, 0, $bytes.Length)
    Write-Host ("[-> gui file] " + $fi.Name + " (" + $bytes.Length + " bytes)")
  }
  $stream.Flush()
}
function Recv-Files($stream, [int]$n) {
  $root = Join-Path $env:TEMP ("clipfiles_" + (Get-Date -Format "yyyyMMdd_HHmmss_fff"))
  New-Item -ItemType Directory -Path $root -Force | Out-Null
  $paths = @()
  for ($i = 0; $i -lt $n; $i++) {
    $h = Read-Line $stream
    if ($null -eq $h) { throw "ket noi dong khi doc header file" }
    $parts = $h.Split(" ")
    $name  = [System.Text.Encoding]::UTF8.GetString([System.Convert]::FromBase64String($parts[1]))
    $size  = [int]$parts[2]
    $bytes = Read-Exact $stream $size
    $out   = Join-Path $root $name
    [System.IO.File]::WriteAllBytes($out, $bytes)
    $paths += $out
    Write-Host ("[<- nhan file] " + $name + " (" + $size + " bytes)")
  }
  $col = New-Object System.Collections.Specialized.StringCollection
  foreach ($p in $paths) { [void]$col.Add($p) }
  try { [System.Windows.Forms.Clipboard]::SetFileDropList($col) } catch { Write-Host "Loi set file clipboard: $_" }
  return "F:" + (File-Sig $paths)
}

# --- ket noi ---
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

$lastSig = Get-CurrentSig     # moc ban dau -> khong phat tan cai da co san
Write-Host "Dang dong bo clipboard (TEXT + FILE). Copy o may nay -> dan duoc o may kia. Ctrl+C de dung."

try {
  while ($true) {
    # 1) Nhan tu may kia
    while ($stream.DataAvailable) {
      $h = Read-Line $stream
      if ($null -eq $h) { throw "ket noi dong" }
      if ($h.StartsWith("TEXT ")) {
        $t = [System.Text.Encoding]::UTF8.GetString([System.Convert]::FromBase64String($h.Substring(5)))
        try { [System.Windows.Forms.Clipboard]::SetText($t) } catch { Write-Host "Loi set text: $_" }
        $lastSig = "T:" + $t
        Write-Host ("[<- nhan text] " + $t.Length + " ky tu")
      }
      elseif ($h.StartsWith("FBEGIN ")) {
        $n = [int]$h.Substring(7)
        $lastSig = Recv-Files $stream $n
      }
    }
    # 2) Clipboard local doi -> gui di
    $sig = Get-CurrentSig
    if ($null -ne $sig -and $sig -ne $lastSig) {
      if ($sig.StartsWith("F:")) {
        Send-Files $stream (Get-FilePaths)
      } else {
        $t   = [System.Windows.Forms.Clipboard]::GetText()
        $b64 = [System.Convert]::ToBase64String([System.Text.Encoding]::UTF8.GetBytes($t))
        Send-Header $stream ("TEXT " + $b64)
        Write-Host ("[-> gui text] " + $t.Length + " ky tu")
      }
      $lastSig = $sig
    }
    Start-Sleep -Milliseconds $PollMs
  }
} finally {
  $stream.Close(); $client.Close()
  if ($Listen) { $listener.Stop() }
}

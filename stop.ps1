# stop.ps1 - Tat tat ca process ngam cua bo cong cu (chuot/ban phim + clipboard).
# Tim theo ten script trong command line -> khong dung toi PowerShell khac.
# Chay tren ca may A lan may B: powershell -ExecutionPolicy Bypass -File stop.ps1

$patterns = @(
  'clip.ps1',
  'controller-edge.ps1', 'controlled-edge.ps1',
  'controller.ps1', 'controlled.ps1',
  'startup-A.vbs', 'startup-B.vbs', 'startup-A.cmd', 'startup-B.cmd'
)
$procNames = @('powershell.exe', 'wscript.exe', 'cscript.exe', 'cmd.exe')

$killed = 0
foreach ($n in $procNames) {
  Get-CimInstance Win32_Process -Filter "Name = '$n'" -ErrorAction SilentlyContinue | ForEach-Object {
    if ($_.ProcessId -eq $PID) { return }          # khong tu kill chinh minh
    $cmd = $_.CommandLine
    if ([string]::IsNullOrEmpty($cmd)) { return }
    foreach ($pat in $patterns) {
      if ($cmd -like "*$pat*") {
        $short = if ($cmd.Length -gt 100) { $cmd.Substring(0, 100) + "..." } else { $cmd }
        Write-Host ("Tat PID " + $_.ProcessId + " [" + $n + "]: " + $short)
        Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue
        $killed++
        break
      }
    }
  }
}
Write-Host ""
if ($killed -eq 0) {
  Write-Host "Khong tim thay process nao cua bo cong cu dang chay."
} else {
  Write-Host ("Da tat $killed process.")
}

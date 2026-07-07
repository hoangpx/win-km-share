@echo off
rem === MAY B (2 man duoi): controller chuot/ban phim + clipboard, ket noi toi may A ===
rem Dat file nay vao Startup folder cua may B de tu chay khi dang nhap.
rem Neu IP may A doi, sua dong SERVER ben duoi.
set DIR=C:\Users\hoangpx\PA
set SERVER=192.168.86.90

start "KM-controller" powershell -ExecutionPolicy Bypass -WindowStyle Minimized -Command "while($true){ try { & '%DIR%\controller-edge.ps1' -Server %SERVER% } catch {}; Start-Sleep 5 }"
start "KM-clip"       powershell -ExecutionPolicy Bypass -WindowStyle Minimized -Command "while($true){ try { & '%DIR%\clip.ps1' -Server %SERVER% } catch {}; Start-Sleep 5 }"

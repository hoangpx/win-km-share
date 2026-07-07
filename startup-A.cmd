@echo off
rem === MAY A (2 man tren): listener chuot/ban phim (8090) + clipboard (8091) ===
rem Dat file nay vao Startup folder cua may A de tu chay khi dang nhap.
set DIR=%USERPROFILE%\Downloads\transfer

start "KM-controlled" powershell -ExecutionPolicy Bypass -WindowStyle Minimized -Command "while($true){ try { & '%DIR%\controlled-edge.ps1' } catch {}; Start-Sleep 3 }"
start "KM-clip"       powershell -ExecutionPolicy Bypass -WindowStyle Minimized -Command "while($true){ try { & '%DIR%\clip.ps1' -Listen } catch {}; Start-Sleep 3 }"

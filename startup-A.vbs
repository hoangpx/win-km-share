' MAY A: chay NGAM controlled-edge + clip -Listen (khong hien cua so)
' Dat file nay vao Startup folder cua may A.
Set sh = CreateObject("WScript.Shell")
dir = sh.ExpandEnvironmentStrings("%USERPROFILE%") & "\Downloads\transfer"
sh.Run "powershell -ExecutionPolicy Bypass -WindowStyle Hidden -Command ""while($true){ try { & '" & dir & "\controlled-edge.ps1' } catch {}; Start-Sleep 3 }""", 0, False
sh.Run "powershell -ExecutionPolicy Bypass -WindowStyle Hidden -Command ""while($true){ try { & '" & dir & "\clip.ps1' -Listen } catch {}; Start-Sleep 3 }""", 0, False

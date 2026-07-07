' MAY B: chay NGAM controller-edge + clip (khong hien cua so)
' Dat file nay vao Startup folder cua may B. Sua SERVER neu IP may A doi.
Set sh = CreateObject("WScript.Shell")
dir = "C:\Users\hoangpx\PA"
server = "192.168.86.90"
sh.Run "powershell -ExecutionPolicy Bypass -WindowStyle Hidden -Command ""while($true){ try { & '" & dir & "\controller-edge.ps1' -Server " & server & " } catch {}; Start-Sleep 5 }""", 0, False
sh.Run "powershell -ExecutionPolicy Bypass -WindowStyle Hidden -Command ""while($true){ try { & '" & dir & "\clip.ps1' -Server " & server & " } catch {}; Start-Sleep 5 }""", 0, False

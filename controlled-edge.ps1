param(
  [int]$Port = 8090
)

# Ban EDGE-SWITCH. Giu controlled.ps1 (toggle) lam fallback.
Add-Type @'
using System;
using System.IO;
using System.Text;
using System.Runtime.InteropServices;
public class MouseCtl {
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int X, int Y);
  [DllImport("user32.dll")] static extern void mouse_event(uint f, uint dx, uint dy, uint d, IntPtr e);
  [DllImport("user32.dll")] static extern void keybd_event(byte vk, byte scan, uint f, IntPtr e);
  [DllImport("user32.dll")] public static extern int GetSystemMetrics(int i);
  const uint LD=0x02, LU=0x04, RD=0x08, RU=0x10, MD=0x20, MU=0x40, WH=0x0800;
  const uint KF_EXT=0x01, KF_UP=0x02;
  public static int SM(int i){ return GetSystemMetrics(i); }
  public static void LeftDown(){  mouse_event(LD,0,0,0,IntPtr.Zero); }
  public static void LeftUp(){    mouse_event(LU,0,0,0,IntPtr.Zero); }
  public static void RightDown(){ mouse_event(RD,0,0,0,IntPtr.Zero); }
  public static void RightUp(){   mouse_event(RU,0,0,0,IntPtr.Zero); }
  public static void MidDown(){   mouse_event(MD,0,0,0,IntPtr.Zero); }
  public static void MidUp(){     mouse_event(MU,0,0,0,IntPtr.Zero); }
  public static void Wheel(int d){ mouse_event(WH,0,0,(uint)d,IntPtr.Zero); }
  public static void KeyDn(int vk, bool ext){ keybd_event((byte)vk,0, ext?KF_EXT:0, IntPtr.Zero); }
  public static void KeyUp(int vk, bool ext){ keybd_event((byte)vk,0,(ext?KF_EXT:0)|KF_UP, IntPtr.Zero); }

  public static void Serve(Stream s) {
    // Gui hinh hoc VIRTUAL SCREEN (gop nhieu man): 76=x,77=y,78=w,79=h
    int vx=GetSystemMetrics(76), vy=GetSystemMetrics(77), vw=GetSystemMetrics(78), vh=GetSystemMetrics(79);
    StreamWriter w = new StreamWriter(s, Encoding.ASCII); w.AutoFlush = true;
    w.WriteLine("GEO "+vx+" "+vy+" "+vw+" "+vh);
    StreamReader r = new StreamReader(s, Encoding.ASCII);
    string line;
    while ((line = r.ReadLine()) != null) {
      if (line.Length == 0) continue;
      int sp = line.IndexOf(' ');
      string cmd = sp < 0 ? line : line.Substring(0, sp);
      if (cmd == "A") {                       // toa do tuyet doi trong virtual screen may A
        int sp2 = line.IndexOf(' ', sp+1);
        int ax = int.Parse(line.Substring(sp+1, sp2-sp-1));
        int ay = int.Parse(line.Substring(sp2+1));
        SetCursorPos(ax, ay);
      }
      else if (cmd == "W")  { Wheel(int.Parse(line.Substring(sp+1))); }
      else if (cmd == "LD") { LeftDown(); }
      else if (cmd == "LU") { LeftUp(); }
      else if (cmd == "RD") { RightDown(); }
      else if (cmd == "RU") { RightUp(); }
      else if (cmd == "MD") { MidDown(); }
      else if (cmd == "MU") { MidUp(); }
      else if (cmd == "KD") {
        int sp2 = line.IndexOf(' ', sp+1);
        int vk = int.Parse(line.Substring(sp+1, sp2-sp-1));
        KeyDn(vk, line.Substring(sp2+1) == "1");
      }
      else if (cmd == "KU") {
        int sp2 = line.IndexOf(' ', sp+1);
        int vk = int.Parse(line.Substring(sp+1, sp2-sp-1));
        KeyUp(vk, line.Substring(sp2+1) == "1");
      }
    }
  }

  public static void EnableCtrlC(){ Console.CancelKeyPress += delegate { Environment.Exit(0); }; }
}
'@

[MouseCtl]::EnableCtrlC()
$vx=[MouseCtl]::SM(76); $vy=[MouseCtl]::SM(77); $vw=[MouseCtl]::SM(78); $vh=[MouseCtl]::SM(79)
$listener = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Any, $Port)
$listener.Start()
Write-Host "Controlled-EDGE (may A) port $Port. Virtual screen: ${vw}x${vh} @ ($vx,$vy)"
Write-Host "IP may nay (dua cho may B):"
Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue |
  Where-Object { $_.IPAddress -ne "127.0.0.1" } |
  ForEach-Object { Write-Host ("  " + $_.IPAddress) }
try {
  while ($true) {
    $client = $listener.AcceptTcpClient()
    $client.NoDelay = $true
    Write-Host "Da ket noi tu $($client.Client.RemoteEndPoint)"
    try { [MouseCtl]::Serve($client.GetStream()) }
    catch { Write-Host "Ngat ket noi: $_" }
    finally { $client.Close() }
    Write-Host "Cho ket noi moi..."
  }
} finally {
  $listener.Stop()
}

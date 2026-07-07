param(
  [Parameter(Mandatory=$true)][string]$Server,
  [int]$Port = 8090,
  [int]$ToggleVk = 0x13,   # 0x13 = Pause/Break: failsafe "ve B ngay". Ctrl+phim nay = THOAT.
  [int]$IntervalMs = 5
)

# Ban EDGE-SWITCH: cham mep TREN (B) -> sang A; cham mep DUOI (A) -> ve B.
# Setup: A = 2 man tren, B = 2 man duoi.
Add-Type @'
using System;
using System.IO;
using System.Net.Sockets;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;

public class EdgeCtl {
  [StructLayout(LayoutKind.Sequential)] public struct POINT { public int x; public int y; }
  [StructLayout(LayoutKind.Sequential)] public struct MSLLHOOKSTRUCT { public POINT pt; public uint mouseData; public uint flags; public uint time; public IntPtr dwExtraInfo; }
  [StructLayout(LayoutKind.Sequential)] public struct KBDLLHOOKSTRUCT { public uint vkCode; public uint scanCode; public uint flags; public uint time; public IntPtr dwExtraInfo; }
  [StructLayout(LayoutKind.Sequential)] public struct MSG { public IntPtr hwnd; public uint message; public IntPtr wParam; public IntPtr lParam; public uint time; public POINT pt; }

  delegate IntPtr HookProc(int nCode, IntPtr wParam, IntPtr lParam);
  [DllImport("user32.dll", SetLastError=true)] static extern IntPtr SetWindowsHookEx(int idHook, HookProc lpfn, IntPtr hMod, uint tid);
  [DllImport("user32.dll")] static extern bool UnhookWindowsHookEx(IntPtr h);
  [DllImport("user32.dll")] static extern IntPtr CallNextHookEx(IntPtr h, int nCode, IntPtr wParam, IntPtr lParam);
  [DllImport("kernel32.dll")] static extern IntPtr GetModuleHandle(string n);
  [DllImport("user32.dll")] static extern bool SetCursorPos(int X, int Y);
  [DllImport("user32.dll")] static extern int GetSystemMetrics(int i);
  [DllImport("user32.dll")] static extern short GetAsyncKeyState(int k);
  [DllImport("user32.dll")] static extern void PostQuitMessage(int n);
  [DllImport("user32.dll")] static extern int GetMessage(out MSG m, IntPtr h, uint a, uint b);
  [DllImport("user32.dll")] static extern bool TranslateMessage(ref MSG m);
  [DllImport("user32.dll")] static extern IntPtr DispatchMessage(ref MSG m);

  const int WH_MOUSE_LL=14, WH_KEYBOARD_LL=13, HC_ACTION=0;
  const int WM_MOUSEMOVE=0x200, WM_LBUTTONDOWN=0x201, WM_LBUTTONUP=0x202,
            WM_RBUTTONDOWN=0x204, WM_RBUTTONUP=0x205, WM_MBUTTONDOWN=0x207,
            WM_MBUTTONUP=0x208, WM_MOUSEWHEEL=0x20A,
            WM_KEYDOWN=0x100, WM_SYSKEYDOWN=0x104, WM_KEYUP=0x101, WM_SYSKEYUP=0x105;
  const int VK_CONTROL=0x11;
  const uint LLMHF_INJECTED=0x1;
  const int MARGIN=3;    // hysteresis: dat cursor cach mep vai px, tranh doi qua lai

  static IntPtr mHook, kHook;
  static HookProc mProc, kProc;
  static StreamWriter writer;
  static Timer flusher;
  static readonly object L = new object();

  static bool onA=false;
  static int ax, ay, lastAx=int.MinValue, lastAy=int.MinValue;   // vi tri ao cua cursor tren A
  static int bvx,bvy,bvw,bvh, avx,avy,avw,avh, cx, cy;
  static int toggleVk;

  static void SendAbsLocked() {   // caller dang giu L
    if (writer!=null && (ax!=lastAx || ay!=lastAy)) { writer.WriteLine("A "+ax+" "+ay); lastAx=ax; lastAy=ay; }
  }
  static void W(string s){ lock(L){ if(onA) SendAbsLocked(); if(writer!=null) writer.WriteLine(s); } }
  static void TimerCB(object st){ lock(L){ if(onA) SendAbsLocked(); } }

  static void SwitchToA(int px){
    SetCursorPos(cx, cy);                       // recenter cursor B
    lock(L){
      double fx = (bvw>1)?(double)(px-bvx)/(bvw-1):0; if(fx<0)fx=0; if(fx>1)fx=1;
      ax = avx + (int)(fx*(avw-1));
      ay = avy + avh - MARGIN;                  // dat gan mep DUOI cua A
      onA = true;
      if(writer!=null){ writer.WriteLine("A "+ax+" "+ay); lastAx=ax; lastAy=ay; }
    }
    Console.WriteLine("[-> MAY A]");
  }
  static void SwitchToB(){
    int bx, by;
    lock(L){
      double fx = (avw>1)?(double)(ax-avx)/(avw-1):0; if(fx<0)fx=0; if(fx>1)fx=1;
      bx = bvx + (int)(fx*(bvw-1));
      by = bvy + MARGIN;                        // dat gan mep TREN cua B
      onA = false;
    }
    SetCursorPos(bx, by);
    Console.WriteLine("[<- MAY B]");
  }

  static IntPtr MouseCB(int nCode, IntPtr wParam, IntPtr lParam){
    if (nCode==HC_ACTION){
      MSLLHOOKSTRUCT d = (MSLLHOOKSTRUCT)Marshal.PtrToStructure(lParam, typeof(MSLLHOOKSTRUCT));
      bool injected = (d.flags & LLMHF_INJECTED)!=0;
      int msg=(int)wParam;
      if (msg==WM_MOUSEMOVE){
        if (!onA){
          if (d.pt.y <= bvy){ SwitchToA(d.pt.x); return (IntPtr)1; }   // cham mep tren -> A
          return CallNextHookEx(mHook, nCode, wParam, lParam);         // dung B binh thuong
        } else {
          if (!injected){
            int dx=d.pt.x-cx, dy=d.pt.y-cy;
            SetCursorPos(cx, cy);
            bool toB=false;
            lock(L){
              ax+=dx; ay+=dy;
              if (ay >= avy+avh) toB=true;                             // vuot mep duoi A -> ve B
              else { if(ax<avx)ax=avx; if(ax>avx+avw-1)ax=avx+avw-1; if(ay<avy)ay=avy; }
            }
            if (toB) SwitchToB();
          }
          return (IntPtr)1;
        }
      }
      else if (onA){   // nut & wheel: forward khi dang o A, nuot local
        if (msg==WM_LBUTTONDOWN){ W("LD"); return (IntPtr)1; }
        else if (msg==WM_LBUTTONUP){ W("LU"); return (IntPtr)1; }
        else if (msg==WM_RBUTTONDOWN){ W("RD"); return (IntPtr)1; }
        else if (msg==WM_RBUTTONUP){ W("RU"); return (IntPtr)1; }
        else if (msg==WM_MBUTTONDOWN){ W("MD"); return (IntPtr)1; }
        else if (msg==WM_MBUTTONUP){ W("MU"); return (IntPtr)1; }
        else if (msg==WM_MOUSEWHEEL){ short dl=(short)((d.mouseData>>16)&0xffff); W("W "+dl); return (IntPtr)1; }
      }
    }
    return CallNextHookEx(mHook, nCode, wParam, lParam);
  }

  static IntPtr KeyCB(int nCode, IntPtr wParam, IntPtr lParam){
    if (nCode==HC_ACTION){
      int msg=(int)wParam;
      bool down=(msg==WM_KEYDOWN||msg==WM_SYSKEYDOWN);
      bool up=(msg==WM_KEYUP||msg==WM_SYSKEYUP);
      if (down||up){
        KBDLLHOOKSTRUCT kb=(KBDLLHOOKSTRUCT)Marshal.PtrToStructure(lParam, typeof(KBDLLHOOKSTRUCT));
        int vk=(int)kb.vkCode;
        if (vk==toggleVk){
          if (down){
            bool ctrl=(GetAsyncKeyState(VK_CONTROL)&0x8000)!=0;
            if (ctrl){ Console.WriteLine("[EXIT] Dang thoat..."); PostQuitMessage(0); }
            else if (onA){ SwitchToB(); }        // failsafe: ep ve B
          }
          return (IntPtr)1;
        }
        if (onA){                                 // forward ban phim khi dang o A
          bool ext=(kb.flags & 0x01)!=0;
          W((down?"KD ":"KU ")+vk+" "+(ext?1:0));
          return (IntPtr)1;
        }
      }
    }
    return CallNextHookEx(kHook, nCode, wParam, lParam);
  }

  public static void Start(string server, int port, int vk, int intervalMs){
    toggleVk = vk;
    bvx=GetSystemMetrics(76); bvy=GetSystemMetrics(77); bvw=GetSystemMetrics(78); bvh=GetSystemMetrics(79);
    cx = bvx + bvw/2; cy = bvy + bvh/2;
    TcpClient client = new TcpClient();
    client.Connect(server, port);
    client.NoDelay = true;
    Stream s = client.GetStream();
    StreamReader r = new StreamReader(s, Encoding.ASCII);
    writer = new StreamWriter(s, Encoding.ASCII); writer.AutoFlush = true;
    string geo = r.ReadLine();                    // "GEO x y w h" tu may A
    string[] g = geo.Split(' ');
    avx=int.Parse(g[1]); avy=int.Parse(g[2]); avw=int.Parse(g[3]); avh=int.Parse(g[4]);
    Console.WriteLine("Ket noi "+server+":"+port);
    Console.WriteLine("May B (duoi): "+bvw+"x"+bvh+" @ ("+bvx+","+bvy+")");
    Console.WriteLine("May A (tren): "+avw+"x"+avh+" @ ("+avx+","+avy+")");
    Console.WriteLine("Dua chuot cham MEP TREN de sang A. O A cham MEP DUOI de ve B.");
    Console.WriteLine("Failsafe: bam phim toggle de ve B ngay. Ctrl+toggle de THOAT.");
    mProc=MouseCB; kProc=KeyCB;
    IntPtr hMod=GetModuleHandle(null);
    mHook=SetWindowsHookEx(WH_MOUSE_LL, mProc, hMod, 0);
    kHook=SetWindowsHookEx(WH_KEYBOARD_LL, kProc, hMod, 0);
    flusher = new Timer(TimerCB, null, intervalMs, intervalMs);
    MSG m;
    while (GetMessage(out m, IntPtr.Zero, 0, 0) > 0){ TranslateMessage(ref m); DispatchMessage(ref m); }
    UnhookWindowsHookEx(mHook); UnhookWindowsHookEx(kHook);
  }
}
'@

Write-Host "controller-EDGE: cham mep tren/duoi de chuyen may. Failsafe toggle VK=$ToggleVk (Pause)."
[EdgeCtl]::Start($Server, $Port, $ToggleVk, $IntervalMs)

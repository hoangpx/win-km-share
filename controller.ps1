param(
  [Parameter(Mandatory=$true)][string]$Server,
  [int]$Port = 8090,
  [int]$ToggleVk = 0x13,   # 0x13 = Pause/Break. (ScrollLock = 0x91, F9 = 0x78)
  [int]$IntervalMs = 5     # nhip gui delta da gom (5ms ~ 200Hz)
)

# Toan bo capture (mouse hook + keyboard hook toggle) + networking nam trong C#,
# vi low-level hook can message loop chay tren dung thread cai hook.
Add-Type @'
using System;
using System.IO;
using System.Net.Sockets;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;

public class RemoteMouse {
  [StructLayout(LayoutKind.Sequential)] public struct POINT { public int x; public int y; }
  [StructLayout(LayoutKind.Sequential)] public struct MSLLHOOKSTRUCT { public POINT pt; public uint mouseData; public uint flags; public uint time; public IntPtr dwExtraInfo; }
  [StructLayout(LayoutKind.Sequential)] public struct KBDLLHOOKSTRUCT { public uint vkCode; public uint scanCode; public uint flags; public uint time; public IntPtr dwExtraInfo; }
  [StructLayout(LayoutKind.Sequential)] public struct MSG { public IntPtr hwnd; public uint message; public IntPtr wParam; public IntPtr lParam; public uint time; public POINT pt; }

  delegate IntPtr HookProc(int nCode, IntPtr wParam, IntPtr lParam);

  [DllImport("user32.dll", SetLastError=true)] static extern IntPtr SetWindowsHookEx(int idHook, HookProc lpfn, IntPtr hMod, uint dwThreadId);
  [DllImport("user32.dll")] static extern bool UnhookWindowsHookEx(IntPtr hhk);
  [DllImport("user32.dll")] static extern IntPtr CallNextHookEx(IntPtr hhk, int nCode, IntPtr wParam, IntPtr lParam);
  [DllImport("kernel32.dll")] static extern IntPtr GetModuleHandle(string name);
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
            WM_MBUTTONUP=0x208, WM_MOUSEWHEEL=0x20A, WM_KEYDOWN=0x100, WM_SYSKEYDOWN=0x104,
            WM_KEYUP=0x101, WM_SYSKEYUP=0x105;
  const int VK_CONTROL=0x11;
  const uint LLMHF_INJECTED=0x1;

  static IntPtr mHook, kHook;
  static HookProc mProc, kProc;   // giu delegate song, tranh bi GC
  static bool capturing=false;
  static int cx, cy;              // tam man hinh de recenter
  static int toggleVk;
  static StreamWriter writer;

  // gom delta di chuyen, flush theo nhip timer
  static int accX, accY;
  static readonly object accLock = new object();
  static readonly object wLock   = new object();
  static Timer flusher;

  static IntPtr MouseCB(int nCode, IntPtr wParam, IntPtr lParam) {
    if (nCode==HC_ACTION && capturing) {
      MSLLHOOKSTRUCT d = (MSLLHOOKSTRUCT)Marshal.PtrToStructure(lParam, typeof(MSLLHOOKSTRUCT));
      bool injected = (d.flags & LLMHF_INJECTED)!=0;
      int msg = (int)wParam;
      if (msg==WM_MOUSEMOVE) {
        if (!injected) {
          int dx = d.pt.x - cx;
          int dy = d.pt.y - cy;
          if (dx!=0 || dy!=0) {
            lock (accLock) { accX += dx; accY += dy; }   // gom, KHONG gui ngay
            SetCursorPos(cx, cy);                         // recenter -> chuot B dung yen
          }
        }
        return (IntPtr)1;
      }
      else if (msg==WM_LBUTTONDOWN){ Btn("LD"); return (IntPtr)1; }
      else if (msg==WM_LBUTTONUP){   Btn("LU"); return (IntPtr)1; }
      else if (msg==WM_RBUTTONDOWN){ Btn("RD"); return (IntPtr)1; }
      else if (msg==WM_RBUTTONUP){   Btn("RU"); return (IntPtr)1; }
      else if (msg==WM_MBUTTONDOWN){ Btn("MD"); return (IntPtr)1; }
      else if (msg==WM_MBUTTONUP){   Btn("MU"); return (IntPtr)1; }
      else if (msg==WM_MOUSEWHEEL){
        short delta = (short)((d.mouseData >> 16) & 0xffff);
        Btn("W "+delta); return (IntPtr)1;
      }
    }
    return CallNextHookEx(mHook, nCode, wParam, lParam);
  }

  static IntPtr KeyCB(int nCode, IntPtr wParam, IntPtr lParam) {
    if (nCode==HC_ACTION) {
      int msg=(int)wParam;
      bool down = (msg==WM_KEYDOWN || msg==WM_SYSKEYDOWN);
      bool up   = (msg==WM_KEYUP   || msg==WM_SYSKEYUP);
      if (down || up) {
        KBDLLHOOKSTRUCT kb = (KBDLLHOOKSTRUCT)Marshal.PtrToStructure(lParam, typeof(KBDLLHOOKSTRUCT));
        int vk = (int)kb.vkCode;
        if (vk == toggleVk) {
          if (down) {
            bool ctrl = (GetAsyncKeyState(VK_CONTROL) & 0x8000) != 0;
            if (ctrl) { Console.WriteLine("[EXIT] Dang thoat..."); PostQuitMessage(0); }
            else Toggle();
          }
          return (IntPtr)1;   // nuot ca down/up cua phim toggle
        }
        if (capturing) {
          bool ext = (kb.flags & 0x01) != 0;   // LLKHF_EXTENDED (mui ten, ctrl/alt phai...)
          Btn((down ? "KD " : "KU ") + vk + " " + (ext ? 1 : 0));
          return (IntPtr)1;   // nuot phim: khong go xuong may B
        }
      }
    }
    return CallNextHookEx(kHook, nCode, wParam, lParam);
  }

  // flush delta da gom (goi khi giu wLock)
  static void Flush() {
    int dx, dy;
    lock (accLock) { dx = accX; dy = accY; accX = 0; accY = 0; }
    if ((dx!=0 || dy!=0) && writer!=null) writer.WriteLine("R "+dx+" "+dy);
  }

  // click/wheel: flush move truoc de giu dung thu tu, roi gui su kien
  static void Btn(string s) {
    lock (wLock) { Flush(); if (writer!=null) writer.WriteLine(s); }
  }

  static void TimerCB(object st) { lock (wLock) { Flush(); } }

  static void Toggle() {
    capturing = !capturing;
    if (capturing) {
      cx = GetSystemMetrics(0)/2;
      cy = GetSystemMetrics(1)/2;
      SetCursorPos(cx, cy);
      Console.WriteLine("[CAPTURE ON]  Chuot + BAN PHIM dang dieu khien MAY A. Bam phim toggle de tra ve may B.");
    } else {
      Console.WriteLine("[CAPTURE OFF] Chuot dung o may B.");
    }
  }

  public static void Start(string server, int port, int vk, int intervalMs) {
    toggleVk = vk;
    TcpClient client = new TcpClient();
    client.Connect(server, port);
    client.NoDelay = true;
    writer = new StreamWriter(client.GetStream(), Encoding.ASCII);
    writer.AutoFlush = true;
    mProc = MouseCB; kProc = KeyCB;
    IntPtr hMod = GetModuleHandle(null);
    mHook = SetWindowsHookEx(WH_MOUSE_LL, mProc, hMod, 0);
    kHook = SetWindowsHookEx(WH_KEYBOARD_LL, kProc, hMod, 0);
    flusher = new Timer(TimerCB, null, intervalMs, intervalMs);
    Console.WriteLine("Da ket noi "+server+":"+port+". Mac dinh CAPTURE OFF.");
    Console.WriteLine("Bam phim toggle de bat/tat. Bam Ctrl + phim toggle de THOAT.");
    MSG m;
    while (GetMessage(out m, IntPtr.Zero, 0, 0) > 0) {
      TranslateMessage(ref m);
      DispatchMessage(ref m);
    }
    UnhookWindowsHookEx(mHook);
    UnhookWindowsHookEx(kHook);
  }
}
'@

Write-Host "Toggle key VK = $ToggleVk (mac dinh 0x13 = Pause/Break). Nhip gui: ${IntervalMs}ms."
Write-Host "Luu y: luc dau CAPTURE OFF -> may B dung binh thuong. Bam toggle de chiem chuot sang A."
[RemoteMouse]::Start($Server, $Port, $ToggleVk, $IntervalMs)

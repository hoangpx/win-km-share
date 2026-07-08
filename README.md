# win-km-share

Share **files**, **mouse/keyboard control**, and the **clipboard** between two Windows
machines over the LAN — using nothing but plain PowerShell scripts.

No admin rights. No installation. No downloaded binaries. Just copy-paste the `.ps1`
text files onto each machine and run.

This was built for **locked-down corporate Windows machines** where you can't install
software, can't run downloaded `.exe` files, and can't change firewall rules — but you
still need to move a file across, or drive one machine from the other.

---

## Why it exists (design constraints)

The tools are shaped by a real, heavily-restricted environment:

- **No administrator rights** on either machine.
- **Inbound firewall on machine B blocks connections**, but B → A works. So **machine A
  is always the listener** and **machine B always connects**. A single TCP connection
  carries traffic both ways.
- **No binaries can be downloaded** (`.exe` blocked), so everything is plain text scripts.
- **No Python**, no network share, no OneDrive/Teams/SharePoint.
- Uses raw `TcpListener` on a high port (>1024) — a non-admin can bind it. (`HttpListener`
  is avoided because it needs a `netsh` URL ACL reservation, which requires admin.)
- Native Win32 APIs are called via C# compiled in-memory with PowerShell `Add-Type`
  (`csc` ships with the .NET Framework, so nothing is downloaded).

## Requirements

- Windows with **Windows PowerShell 5.1** (STA host — needed for clipboard sync).
- .NET Framework (present by default on Windows).
- Both machines on the same LAN; **B able to reach A** (wired LAN recommended to avoid jitter).

## Components

| Script | Runs on | Purpose |
|---|---|---|
| `receiver.ps1` | A | File transfer listener (port 8080) |
| `send.ps1` | B | Push a file to A |
| `get.ps1` | B | Pull a file from A |
| `controlled.ps1` | A | Mouse/keyboard target — **toggle** mode (port 8090) |
| `controller.ps1` | B | Mouse/keyboard source — **toggle** mode (press a hotkey to capture) |
| `controlled-edge.ps1` | A | Mouse/keyboard target — **edge-switch** mode |
| `controller-edge.ps1` | B | Mouse/keyboard source — **edge-switch** mode (move to a screen edge to cross over) |
| `clip.ps1` | A & B | Clipboard (text) sync (port 8091) |
| `startup-A/B.cmd` `.vbs` | A & B | Auto-start at logon (`.vbs` runs hidden) |

Bypass execution policy with `powershell -ExecutionPolicy Bypass -File x.ps1`, or paste the
script body straight into a PowerShell window (pasted commands aren't subject to the policy).

---

## Quick start

### 1. File transfer

```powershell
# Machine A (prints its IP + save folder):
powershell -ExecutionPolicy Bypass -File receiver.ps1

# Machine B — push / pull:
powershell -ExecutionPolicy Bypass -File send.ps1 -Server <IP-of-A> -File .\file.xlsx
powershell -ExecutionPolicy Bypass -File get.ps1  -Server <IP-of-A> -Name file.xlsx
```

### 2. Mouse & keyboard — toggle mode

```powershell
# Machine A (the machine being controlled):
powershell -ExecutionPolicy Bypass -File controlled.ps1

# Machine B (the machine you drive from):
powershell -ExecutionPolicy Bypass -File controller.ps1 -Server <IP-of-A>
```

Press **Pause** (configurable via `-ToggleVk`) to capture: while captured, B's mouse and
keyboard drive A and are swallowed locally (no accidental clicks on B). Press Pause again
to return to B.

### 3. Mouse & keyboard — edge-switch mode (Synergy-style)

```powershell
# Machine A:
powershell -ExecutionPolicy Bypass -File controlled-edge.ps1

# Machine B:
powershell -ExecutionPolicy Bypass -File controller-edge.ps1 -Server <IP-of-A>
```

Assumes **A's monitors are physically above B's**. Push the cursor to B's **top edge** to
cross to A's **bottom edge**; push to A's bottom edge to come back. Mouse and keyboard both
follow. **Pause** is a failsafe ("return to B now"); **Ctrl+Pause** exits.

### 4. Clipboard sync (text **and** files)

```powershell
# Machine A:
powershell -ExecutionPolicy Bypass -File clip.ps1 -Listen

# Machine B:
powershell -ExecutionPolicy Bypass -File clip.ps1 -Server <IP-of-A>
```

Copy **text** on one machine, paste on the other (~0.4s latency). Copy **files** in
Explorer (Ctrl+C) and paste them (Ctrl+V) on the other machine — the bytes are transferred
and rebuilt into a real file-drop clipboard entry (written to a temp folder on the
receiving side). Runs independently on its own port, so it doesn't interfere with the
control scripts.

### 5. Auto-start at logon (no admin)

Copy the launcher for each machine into the user **Startup** folder (`shell:startup`):

- `.cmd` launchers open minimized windows.
- `.vbs` launchers run **fully hidden** (no window, no flash).

The B-side launcher retries the connection until A is up. To stop hidden instances, kill
the *Windows PowerShell* processes in Task Manager.

---

## How it works

- **One connection, both directions.** A listens (`TcpListener`), B connects
  (`TcpClient`). Commands are newline-delimited ASCII.
- **Input synthesis** on A uses `SetCursorPos` / `mouse_event` / `keybd_event` via P/Invoke.
- **Input capture** on B uses low-level hooks (`WH_MOUSE_LL`, `WH_KEYBOARD_LL`) so local
  input can be swallowed while controlling A.
- **Smoothness:** A's receive loop runs entirely in compiled C# (not interpreted
  PowerShell); B coalesces mouse deltas and flushes them on a ~200 Hz timer to cut packet
  count. `TcpClient.NoDelay` disables Nagle for low latency.
- **Edge-switch:** A sends its virtual-screen geometry on connect; B runs an on-A / on-B
  state machine, maps the X coordinate proportionally across multi-monitor desktops, and
  sends absolute positions.
- **Clipboard:** both sides poll the clipboard. Text is base64-encoded (safe across
  newlines); files are sent as `name` + `size` + raw bytes over a binary-safe frame and
  written to a temp folder on the receiver, then re-published as a `CF_HDROP` file-drop
  list via `System.Windows.Forms.Clipboard`. A signature of the last value is remembered
  to avoid echo loops.

## Limitations

- File transfer reads whole files into RAM — fine for small/medium files. No chunking,
  resume, or checksums yet. Filenames with spaces aren't handled by the header parser.
- Traffic is **plaintext, unencrypted** — intended for a trusted LAN only.
- Keyboard forwarding uses virtual-key codes; differing keyboard layouts between machines
  may map some characters differently.
- Clipboard file sync transfers **files only** (folders are skipped) and reads each file
  fully into RAM; no images yet. Received files land in `%TEMP%\clipfiles_*` and aren't
  auto-cleaned.
- Multi-monitor edge crossing uses the whole virtual screen; monitors that aren't aligned
  along the shared edge may leave a "dead corner".

## Roadmap

- Clipboard folder support + auto-cleanup of received temp files.
- Large-file streaming with resume + checksum.
- Hide B's cursor while controlling A; per-monitor edge geometry.
- Optional S3 fallback (outbound HTTPS 443 only) when the LAN is fully blocked.

## Contributing

Issues and pull requests are welcome. This is a small, dependency-free project — please
keep changes to plain PowerShell + in-line C# (`Add-Type`) so it stays copy-paste runnable
on locked-down machines with no installs.

## License

[MIT](LICENSE)

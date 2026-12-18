# FerBrowser — Windows desktop shell

A Windows desktop shell for the FerBrowser core, written in pure
Ferra: no C, no FFI (Ferra has none), no linked user32/gdi32
imports. The shell finds the Win32 API at runtime from its own PE
import directory and calls it through a single inline-assembly
trampoline.

## Build

Requires the Ferra compiler (4.11.0+) and, for networking, a
Ferra build whose `std::net` supports the Windows target
(the shell depends on the `ferbrowser` package in `..`, which
fetches pages over HTTP/HTTPS).

```sh
# from this directory, with ferra on PATH (or set FERRA=/path/to/ferra)
./build.sh
# -> target/ferbrowser.exe

# equivalent manual commands:
ferra check
ferra build --target windows-x86_64
```

Run `target/ferbrowser.exe [url]` on Windows (default start page
`https://example.com/`). The Ferra Windows target currently emits
a console-subsystem PE, so a console window opens alongside the
browser window; the shell logs bootstrap/navigation lines there.

`ferra test` runs the PE-parser unit tests on any host (they use a
synthetic in-memory PE image). `ferra check` type/borrow-checks
the shell on any host. The shell itself only runs on Windows:
`win_bootstrap` scans its own PE image, which does not exist in a
Linux/macOS build.

## Logo

Change logo: replace `../assets/ferbrowser.ico` and rebuild (`ferra build --target windows-x86_64`); no code changes. The `[windows] icon` key in `ferra.toml` embeds it into the exe (icon id 1: Explorer, taskbar, Alt+Tab); the shell also loads it with `LoadImageW` for the window class, falling back to `ferbrowser.ico` next to the exe (`packaging/install.ps1` copies it there).

## How it works

### Bootstrapping Win32 without FFI (`src/win32.fer`)

1. A bare Ferra `fn` coerces to a function value whose slot holds
   the code address; reading the slot gives an address inside our
   own `.text`.
2. Scanning down page by page finds the image base. A candidate
   page must contain `MZ`, a PE signature, a PE32+ optional
   header, and a `SizeOfImage` covering the code address, so a
   stray `MZ` inside the image cannot match. The scan stays on
   mapped pages and stops at the base page.
3. Our own import directory names `kernel32.dll` (the Ferra
   Windows runtime always imports it) and the IAT holds live
   function addresses. Some kernel32 functions are forwarded and
   actually live in `kernelbase.dll`, so each distinct module
   behind the IAT is located the same way and its export table is
   searched for `LoadLibraryA` and `GetProcAddress`; whichever
   module exports them wins.
4. `LoadLibraryA("user32.dll")` / `LoadLibraryA("gdi32.dll")`
   plus `GetProcAddress` resolve the rest of the surface
   (window creation, message polling, GDI blitting, …).
   Unresolved names are reported by name and the shell exits
   instead of calling through a null address.

### Calling Win64 (`win_call`)

One `asm!` block: arguments 1–4 pinned to `rcx`/`rdx`/`r8`/`r9`,
arguments 5–12 copied from an argument block to
`[rsp+32..rsp+88]` (past the 32-byte shadow space), `rsp`
dynamically 16-aligned before `call r10` (the same trick the
Ferra runtime uses before calling an import), callee-saved
`rbx`/`rsi`/`rdi`/`r12`–`r15` pushed and popped around the call.
`rbp` is the Ferra frame pointer and Win64 callees preserve it.

Two encoder facts worth knowing (both verified by disassembling
probe executables):

- The direct `asm!` encoder emits the displacement byte *before*
  the SIB byte for `[rsp+disp]` operands, which decodes as a
  different instruction. Stack-argument stores therefore go
  through `rsi` loaded with `lea rsi, [rsp]`.
- `&raw` of a `Vec` element through a `&mut Vec` is a codegen
  error; a reference `asm!` operand is passed as its address,
  which is used instead (`win_words_addr`).

Packed Win32 structures (`MSG`, `WNDCLASSEXA`, `BITMAPINFO`,
C strings, the framebuffer) live in `Vec<i64>` word buffers:
Ferra `Vec` elements are uniform 8-byte slots, so a `Vec<i64>`
is exactly packed bytes in memory, while `Vec<u8>`/`Vec<u32>`
are not.

### Window and message loop (`src/main.fer`)

The window procedure is `DefWindowProcA` itself — no callback
ever enters Ferra code (a Ferra function expects the internal
register assignment; Win64 would pass `rcx`/`rdx`/`r8`/`r9`).
The shell polls `PeekMessageA`, handles paint/mouse/wheel/keys/
chars/size/close itself, and dispatches the rest to
`DefWindowProcA`. Painting blits a software XRGB framebuffer
with `SetDIBitsToDevice`, outside `WM_PAINT` when content
changes and after `ValidateRect` when Windows asks for a
repaint. Resize relayout is debounced (~90 ms after the last
`WM_SIZE`).

Chrome (tab strip, back/forward/reload/home, address bar,
scrollbar, status bar) is drawn into the same framebuffer as the
page raster (`pai_raster_packed_images`), with text from the
FerBrowser Inter atlas. Page interaction mirrors the FerOS
shell: layout hit-testing (text runs, then smallest containing
box) → `web_page_click` → `web_page_take_nav_url`, with
relative-link fallback through the `url` module.

## Features

- Tabs (up to 8): click to switch, `+` / Ctrl+T for a new tab,
  `x` / Ctrl+W to close (closing the last tab exits).
- Per-tab history (back/forward, Alt+Left/Right), reload
  (button, F5, Ctrl+R), home button.
- Address bar: click or Ctrl+L to focus (selects all), type,
  Enter navigates, Esc restores, Backspace edits. Bare hosts
  assume HTTPS; `C:\path\page.html` opens a local file.
- `about:home`, `about:about`, `file://`, `data:text/html`,
  `http://`, `https://` (external CSS/images, JS, timers,
  fetch/XHR via the core).
- Scrolling: mouse wheel, scrollbar clicks, PageUp/PageDown,
  arrows, Space, Home/End.
- Link hover shows the target in the status bar and switches
  to the hand cursor; window title follows the page title.
- JS timers pump in the message loop; DOM mutations re-render,
  page-requested navigations are performed.

## Honest limits

- One live page at a time: switching tabs reloads, so JS state
  does not survive a switch (same model as the FerOS shell).
- Page loads are synchronous and block the UI; the status bar
  repaints with "Loading …" first.
- No text selection, no typing into page form fields, no
  downloads, no persistent profile/cookies, no find-in-page,
  no zoom, no horizontal scrolling.
- Address-bar input is BMP-only (UTF-16 surrogate pairs are
  ignored); the window title is set through the ANSI API, so
  non-ASCII titles may garble.
- Console-subsystem PE: a console window accompanies the
  browser (Ferra Windows target limitation).
- Verified so far: `ferra check`, `ferra fmt --check`, PE-parser
  unit tests against a synthetic image (`ferra test`, 2 passed),
  `ferra build --target windows-x86_64` producing
  `target/ferbrowser.exe` (PE32+, console subsystem 3, imports
  kernel32/shell32/ws2_32 only — user32/gdi32 are resolved at
  runtime), and the `win_call` byte pattern (callee-saved pushes,
  dynamic stack alignment, shadow-space stores, `call r10`)
  present in the built `.exe`. Not yet verified on a real
  Windows machine — first run there is the real gate
  (bootstrap, window creation, blitting, input).

## Packaging / installer

The build emits a console-subsystem PE. For a window-only copy:

```sh
python3 packaging/make-gui-subsystem.py \
  target/ferbrowser.exe target/ferbrowser-gui.exe
```

This flips the PE subsystem field to GUI (2); the entry point
does not require a console. Diagnostics then go nowhere, so keep
the console copy for debugging bootstrap failures.

`packaging/install.ps1` is a per-user installer (no admin):
it copies `ferbrowser.exe` to `%LOCALAPPDATA%\FerBrowser` and
creates Desktop + Start Menu shortcuts;
`packaging/uninstall.ps1` removes both. A distributable zip is
the GUI exe + the two scripts + this README. There is no
MSI/NSIS setup.exe yet and the binary is unsigned, so Windows
SmartScreen will warn on first run.

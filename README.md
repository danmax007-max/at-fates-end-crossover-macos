# At Fate's End Demo — macOS CrossOver Fix

Fix and optimal configuration for running **At Fate's End Demo** (Steam AppID `5321980`, Thunder Lotus) via Steam inside **CrossOver 26.3.0** on Apple Silicon macOS.

## Tested Environment
- **Hardware:** Apple Silicon (tested on Apple M5 Max at 4K `3840x2160` with High Resolution Mode enabled)
- **macOS:** macOS 27.3
- **CrossOver:** 26.3.0 (`win10_64` bottle)
- **Game Engine:** Unity 6 (`6000.3.27f2`, Mono / `MonoBleedingEdge`, x86-64, Direct3D 11)

---

## Root Cause: Boot Screen Freeze

On a fresh install under CrossOver/Wine, **At Fate's End Demo** launches and initializes Direct3D 11 normally, then stalls indefinitely on the boot screen with the following exception in `Player.log`:

```text
INIT: Critical boot step failed. Exception follows:
IOException: Unknown error (0x3d73dc0) : 'C:\users\crossover\AppData\LocalLow\Thunder Lotus\At Fate's End\SAVE_OPTIONS.sav'
  at System.IO.FileSystem.GetLastWriteTime (System.String fullPath)
  at System.IO.File.GetLastWriteTime (System.String path)
  at PCSaveSystem`1[T].Load ()
  at SaveManager.LoadOptionsFile ()
...
INIT: Game startup sequence failed; the game will stay on the boot screen.
```

### Why This Happens
1. During startup (`LoadOptions`, `LoadUserInfo`, `LoadSave`), `PCSaveSystem<T>.Load()` calls `System.IO.File.GetLastWriteTime()` on save files that do not exist yet.
2. Wine's `NtQueryFullAttributesFile` / `NtQueryDirectoryFile` correctly returns `STATUS_OBJECT_NAME_NOT_FOUND` (`0xc0000034`) / `STATUS_NO_SUCH_FILE` (`0xc000000f`).
3. Unity 6's embedded Mono runtime (`mono-2.0-bdwgc.dll`) reads a corrupted pointer-like value (e.g., `0x3d73dc0`, `0x112fc80`, `0x18342c0`) from `Marshal.GetLastWin32Error()` instead of `ERROR_FILE_NOT_FOUND` (`2`).
4. Instead of returning the default `1601-01-01` timestamp for missing files, `System.IO.FileSystem.GetLastWriteTime` throws an unhandled `IOException` and aborts the game's boot sequence.

---

## Important: Use D3DMetal (Not DXMT) with Steam

**Do not use DXMT** when launching via Steam:
- Under **DXMT**, Unity logs `GpuFence::Create(): Failed to create ID3D11Fence, error 0x80004005` and crashes during `LoadPersistent` / `LoadPauseScreen` seconds after Steam Overlay (`gameoverlayui64.exe`) attaches.
- Under **D3DMetal** (or **Auto**, which selects D3DMetal), `ID3D11Fence` and Steam Overlay work cleanly, and subsequent launches warm up all 76 shaders (2,159 combinations) in `~0.11s`.

---

## Quick Fix

Run the included script, passing the name of your CrossOver bottle:

```bash
chmod +x fix-bottle.sh
./fix-bottle.sh "Fate Ends"
```

What the script does (only touches the specified bottle):
1. Creates the 6 required 0-byte placeholder `.sav` files in `drive_c/users/crossover/AppData/LocalLow/Thunder Lotus/At Fate's End/` (only if they don't already exist — existing saves are never overwritten):
   - `SAVE_OPTIONS.sav` & `SAVE_OPTIONS_BACKUP.sav`
   - `USER_INFO.sav` & `USER_INFO_BACKUP.sav`
   - `SF_SAVE_GAME0.sav` & `SF_SAVE_GAME_BACKUP0.sav`
2. Sets `"CX_GRAPHICS_BACKEND" = "d3dmetal"` in `cxbottle.conf` (pass `--keep-graphics` to skip this step).

> **Note:** If Steam is already running inside the bottle after changing the graphics backend, quit and relaunch Steam (or restart the bottle) so Steam and the game pick up **D3DMetal**.

---

## Manual Fix

1. Create the save directory if it doesn't exist and touch the placeholder save files:
   ```bash
   SAVE_DIR="$HOME/Library/Application Support/CrossOver/Bottles/<BOTTLE_NAME>/drive_c/users/crossover/AppData/LocalLow/Thunder Lotus/At Fate's End"
   mkdir -p "$SAVE_DIR"
   for f in SAVE_OPTIONS.sav SAVE_OPTIONS_BACKUP.sav USER_INFO.sav USER_INFO_BACKUP.sav SF_SAVE_GAME0.sav SF_SAVE_GAME_BACKUP0.sav; do
     [ -f "$SAVE_DIR/$f" ] || touch "$SAVE_DIR/$f"
   done
   ```
   Because these files exist on disk, `GetFileAttributesExW` succeeds and never triggers Mono's broken `GetLastWin32Error()` path. The game gracefully treats the 0-byte files as a fresh state (`No resumable save → INITIAL`) and overwrites them normally once you play and adjust settings.

2. In CrossOver, keep **Graphics** set to **D3DMetal** (or **Auto**).

---

## Recommended Bottle & Steam Settings

- **Bottle Type:** Windows 10 (64-bit)
- **Graphics:** **D3DMetal** (required for `ID3D11Fence` + Steam Overlay stability)
- **MSync:** **On**
- **DLSS:** **Off** (not applicable to this D3D11 game)
- **High Resolution Mode (Retina / 4K):** **Verified working at 4K (`3840x2160`)** on Apple Silicon (Off runs at `1920x1080`)
- **Saving & AutoSaves:** Verified across full gameplay sessions — `SAVE_OPTIONS.sav`, `USER_INFO.sav`, `SF_SAVE_GAME0.sav`, their `_BACKUP` counterparts, and `AutoSaves/*.sav` all save and reload cleanly.
- **Steam Launch Options:** None required
- **Controller Support:** Uses Rewired (`DirectInput` / `WindowsGamingInput`) alongside Steam's `SDL3` input layer. Keep **Steam Input enabled** (`Properties → Controller → Enable Steam Input`) for reliable DualSense, Xbox, and Switch Pro gamepad support.

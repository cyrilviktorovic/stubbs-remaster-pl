# Stubbs the Zombie (2021 Remaster) — Polish Localization Patcher

[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)

An automated Polish localization installer for **Stubbs the Zombie in Rebel Without a Pulse (2021 Remaster)** on Windows.

This repository redistributes **no copyrighted game binaries, audio, or textures**. Instead, it runs locally on your PC using built-in Windows PowerShell and .NET (zero third-party dependencies) to transfer and adapt the Polish localization directly from your own copy of the **2005 release with Polish localization** into the **2021 Remaster** in seconds.

## Features

- **Complete Polish text & subtitles (876/876 lines):**
  - Extracts original Polish UI and HUD strings directly from the 2005 version (`maps\*.map`, converted from CP1250 to UTF-8).
  - Translates all new UI elements introduced in the 2021 Remaster (modern controllers, co-op, settings).
  - Provides full Polish dialogue subtitles transcribed from the Polish voice-over (the 2005 version had no dialogue subtitles; the subtitle feature was introduced in the 2021 Remaster).
  - Appends a native `polish` language table directly into the 2021 Remaster's `localization\localization.bin` and activates Polish automatically.
- **Localized Polish textures:**
  - Extracts localized in-world, screen, and UI textures from the 2005 version, upscales lower-resolution textures 2x using Catmull-Rom interpolation, and encodes them on the fly to the 2021 Remaster's native DXT1/DXT3 format while preserving original lower mip levels.
- **Optional full Polish voice-over & lip-sync:**
  - **[1] Full Polish version (default):** text, subtitles, textures, full Polish voice-over, and lip-sync data transferred losslessly from the 2005 version (`maps\*.map`), with the engine's map cache buffer limit expanded from 384 MB to 1 GB.
  - **[2] Cinema mode (text & subtitles only):** Polish text, subtitles, and textures with the original English voice-over.
  - Re-run `install_pl.bat` at any time to switch between modes cleanly.
- **Compact backup & bit-exact uninstall:**
  - Stores a lightweight delta backup (`backup_before_pl`, ~36 MB) rather than duplicating gigabytes of map archives, allowing `uninstall_pl.bat` to restore every modified file bit-for-bit in seconds.

## Requirements

1. Windows 10 / 11 (uses built-in `cmd`, Windows PowerShell, and .NET Framework).
2. An installed PC copy of **Stubbs the Zombie in Rebel Without a Pulse (2021 Remaster)**.
3. Your own copy of *Stubbs the Zombie* (**2005 release with Polish localization**) on disk (the folder containing `maps\*.map`).

## Installation

1. Download or clone this repository.
2. Run `install_pl.bat`.
3. Confirm the detected **2021 Remaster** folder or select it manually.
4. Confirm or select the folder of the **2005 version (Polish)**.
5. Choose the installation mode:
   - `[1]` **Full Polish version** *(default)* — text, subtitles, textures, and Polish voice-over.
   - `[2]` **Cinema mode** — text, subtitles, and textures (English voice-over).
6. To enable dialogue subtitles in-game, go to:
   `USTAWIENIA -> GRAFIKA I DŹWIĘK -> NAPISY`.

### Unattended CLI Usage (Optional)

```bat
install_pl.bat "C:\Path\To\2021_Remaster" "/donor:C:\Path\To\2005_Polish" /mode:full /quiet
```

Supported flags: `/mode:full`, `/mode:text`, `/donor:<path>`, `/quiet`.

## Uninstallation

Run `uninstall_pl.bat` (the 2005 version folder is no longer needed). It restores `StubbsTheZombie.exe`, `localization\localization.bin`, and all `maps64\*.map` files bit-for-bit and removes `backup_before_pl`.

## Project Structure

```text
.
├── install_pl.bat                 # Interactive Polish installer wrapper
├── uninstall_pl.bat               # Interactive Polish uninstaller wrapper
├── LICENSE                        # MIT License
├── README.md                      # Documentation (English)
├── README_PL.txt                  # User guide (Polish)
└── patch_files/
    ├── patcher_stubbs_pl.ps1      # PowerShell + embedded C# patcher engine
    └── patch_data.json            # Tag lists, EXE hunks, donor text coordinates & Remaster/subtitle strings
```

## Disclaimer & License

This is an unofficial, non-commercial community project and is not affiliated with, endorsed by, or associated with the developers or publishers of *Stubbs the Zombie*. All game titles, trademarks, and user-supplied game assets remain the property of their respective owners.

The patcher scripts and tooling in this repository are released under the **[MIT License](LICENSE)** — Copyright © 2026 Cyril Viktorovič.

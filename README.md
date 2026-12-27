# Digimon World Reloaded on Steam Deck

An unofficial, single-file setup helper for a **fresh install** on SteamOS. This beta sets up one Steam shortcut, Proton, the disc path and two controller preferences. It runs the game locally on the Deck. You still choose your own files and select **Install** and **Play** in the official launcher.

## Before you start

- Have internet access, at least 6 GiB free on the internal drive, and the built-in Steam client signed in. Finish downloads, close games and save your work. The helper closes and reopens Steam up to twice.
- Get the official `DigimonWorldReloaded-Setup.exe` from the Reloaded project Discord. Only the installer fingerprint below is accepted. Review the game's terms before continuing. The helper runs that installer with its default destination in silent mode.
- Have your own USA Digimon World disc dump. Keep the single-track `.cue` and matching `.bin` together. The BIN name, including capital letters, must match the name in the cue sheet.
- If you already have Reloaded installed, use your current shortcut. This helper doesn't migrate an existing install. Don't delete an existing shortcut or prefix to make space for this one.
- A physical keyboard and mouse make this easier. The Deck controls and touchscreen also work. No PC or administrator password is required.

## Run it

1. Press **Steam → Power → Switch to Desktop**. Open **Dolphin**, the folder icon on the taskbar, and go to **Downloads**. Use the right trackpad to move the pointer, R2 to click and L2 to right-click.
2. If you have the helper ZIP, right-click it and choose **Extract → Extract Here**. Use the extracted `Install-Reloaded.sh`. If you already have the script, skip extraction. Put the official setup EXE beside the script or in Downloads.
3. Open the script in a text editor if you want to check what it does. Right-click the script, open **Properties → Permissions**, enable **Is executable** if needed and select **OK**. Run the script using **Run in Konsole** or **Execute**. Keep it open while Steam restarts.
4. If asked to install **Proton 11.0**, let Steam install it to internal storage and wait for it to finish. Confirm your Steam profile. Select the official installer if asked, then choose the small **.cue** file. The helper checks and copies both disc files. If a launcher opens while the helper is still installing, follow the helper's prompt to close it.
5. When the shortcut is ready, use the touchscreen to select **Install** in the official launcher. Wait for **Play**, then select it. New versions can spend several minutes compiling shaders. A short pause at 0% is normal.
6. After the first launch, close the game and launcher. Double-click **Return to Gaming Mode** on the desktop. The shortcut is under **Library → Non-Steam → Digimon World Reloaded**. Keep the installed `Games/DigimonWorldReloaded` folder in place.

## Controls

Use Steam Input's **Gamepad** layout. Click the right stick (R3) to open Settings. Use the bumpers to switch tabs, A to confirm and B to go back. Use the touchscreen in the launcher.

For a new preferences file the helper selects Xbox button names and adds R3 to **Open Settings**, keeping Esc and F1. It leaves other bindings to Reloaded. If existing preferences were kept, use **Settings → Controls** in the game to set those options manually. Avoid adding a keyboard layout on top of the gamepad controls.

## What it changes

- Copies the installer into `~/Games/DigimonWorldReloaded/DeckSetup` and the disc pair into `~/Games/DigimonWorldReloaded/Source`. The originals stay in place.
- With Steam closed, backs up and edits the active user's `shortcuts.vdf` and Steam's `config/config.vdf`. It adds the installer through Proton 11, waits for Steam to finish, then changes that same entry to the launcher. This keeps the same Proton prefix. No Target or Start In paths to type.
- Writes a disc path and controller preferences only when the respective files are absent. Reloaded validates the disc itself. Saves live in the Proton prefix, separate from any emulator memory cards.
- The helper contains no game data, uploads no files and makes no direct web requests. Steam and the official launcher handle their own downloads and network activity. It doesn't use sudo, install a background service or modify SteamOS security.

## Recovery and backups

If interrupted, finish or close any open installer or launcher and run the same script again from Desktop Mode. A completed install is detected without creating another shortcut. If Steam restarted before opening the launcher, select **Play** on its library entry. If Steam says a game is running, close that game normally first.

The helper keeps dated Steam configuration backups under `~/Games/DigimonWorldReloaded/DeckSetup/backups`. These can contain private information. **Never share this folder or your Steam configuration.** If restoring is necessary, exit Steam completely and make a current backup first. Restoring older files can undo later library or settings changes. A `no-prior-shortcuts.txt` marker means no shortcuts file existed at that step.

Before removing a shortcut, back up your saves using **Settings → Game → Open the saves folder** in Reloaded. Removing a non-Steam shortcut may remove its prefix. Setup backups do not include your game progress.

## Technical checks

The script is Bash with embedded Python 3. It uses normal SteamOS tools including KDialog and Steam. Unsupported format changes stop setup. Do not disable verification to run a new installer.

| Required input | Bytes | Expected fingerprint |
| --- | ---: | --- |
| Official installer | 45,615,492 | SHA-256 `3d9e75a1533e4a1dc9e8afd475d69ea9e24575a2fd5928564ee31b0949f2c347` |
| USA disc BIN | 381,771,936 | SHA-1 `5611645da66183e30d11fb6c11a2784ff47e1fdb` |

Compare the script or ZIP with `SHA256SUMS` to check the tested build. In a terminal opened in the source directory, the following commands check a local copy.

```sh
sha256sum --check --ignore-missing SHA256SUMS
bash -n Install-Reloaded.sh
python3 -I -B test_helper.py
```

The fixture tests use temporary folders and simulated Steam launches. On a Deck, `bash Install-Reloaded.sh --check` reads the Steam layout and checks Proton availability without writing anything. This does not start an install.

**Beta testing** covered one Steam Deck running SteamOS 3.9.10 in Desktop Mode with Proton 11 already installed. A clean run installed the launcher, downloaded Reloaded 1.4.8 through the launcher and reached the title screen twice. R3, the D-pad, left stick, bumpers, A and B were checked in menus through Steam's virtual controller. R3 persisted after relaunch. A separate interrupted setup resumed successfully. Repeating setup after completion left the shortcut and preferences unchanged.

The remaining v1 checks can all be done on the same Deck. Launch from Gaming Mode, test movement and menu controls with the built-in buttons and sticks, then save, quit, relaunch and load that save. Installing Proton when it is missing remains untested. Other discs, third-party Steam clients and modified Steam configurations are outside current test coverage.

## Licence

The MIT licence in `LICENSE` covers this independent helper, its tests and instructions only. Include the licence when redistributing the helper. All rights in the game, launcher, installer and original PlayStation title remain with their respective owners. This project is unaffiliated with the game developers, Valve and Bandai Namco.

AI helped me write and test this helper and clarify these instructions. If something doesn't make sense, please ask.

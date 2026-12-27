# Digimon World Reloaded on Steam Deck

An unofficial, single-file setup helper for a **fresh install** on SteamOS. This beta sets up one Steam shortcut, Proton, the disc path and two controller preferences. It runs the game locally on the Deck. You still choose your own files and select **Install** and **Play** in the official launcher.

## Before you start

- Have internet access, at least 6 GiB free on the internal drive, and the built-in Steam client signed in. Finish downloads, close games and save your work. The helper closes and reopens Steam up to twice.
- Get the Windows setup EXE from the Reloaded project's official Discord. Review the game's terms. **You choose which EXE runs.** The helper does not authenticate the installer or check its version. Only select a file you trust. Proton can run programs with access to your personal files.
- Have your own USA Digimon World disc dump. Keep the single-track `.cue` and matching `.bin` together. The BIN name, including capital letters, must match the name in the cue sheet.
- If you already have Reloaded installed, use your current shortcut. This helper doesn't migrate an existing install. Don't delete an existing shortcut or prefix to make space for this one.
- A physical keyboard and mouse make this easier. The Deck controls and touchscreen also work. No PC or administrator password is required.

## Run it on your Deck

1. Press **Steam → Power → Switch to Desktop**. Open this page in a browser on your Deck.
2. Download **[Install-Reloaded.desktop](https://github.com/Skribbli/digimon-world-reloaded-steam-deck/releases/download/v0.4.0-beta.1/Install-Reloaded.desktop)**. You only need this one helper file. No ZIP, terminal or separate script is required. You can also open the [helper source](Install-Reloaded.desktop) and choose **Download raw file**.
3. Save the official setup EXE in **Downloads** too. The name may include a version or a number added by your browser. Keep your matching `.bin` and `.cue` together.
4. Open **Dolphin** (the folder icon on the taskbar), then **Downloads**. Use the right trackpad to point, R2 to click and L2 to right-click. Double-click **Install-Reloaded.desktop**. Check that the warning names **Install Digimon World Reloaded** and choose **Continue** if you trust the file.
5. If Steam needs **Proton 11.0**, let it finish installing. Choose the Reloaded **setup EXE**, check the file path and Steam profile, then choose **Yes**. Choose the small **.cue** file. The helper copies the files, restarts Steam and runs setup with the default options. If prompted, keep the default folder and close the installer or early launcher window when it finishes.
6. When the shortcut is ready, tap **Install** in the official launcher. Wait for **Up to date**, then select **Play**. Compiling shaders on the first run can take several minutes, including a pause at 0%.
7. Close the game and launcher. Double-click **Return to Gaming Mode** on the desktop. Select **Library → Non-Steam → Digimon World Reloaded**. Keep the installed `Games/DigimonWorldReloaded` folder in place.

If Dolphin offers **Execute**, choose it. If it only opens a text editor, check that the filename ends in `.desktop`, then right-click the file, choose **Properties → Permissions**, enable **Is executable** and try again. Do not disable system-wide safety prompts.

## Updates

Already playing? Open your usual Steam shortcut while online. The official launcher checks for updates automatically. Wait for **Up to date** before pressing **Play**. You don't need to run the helper again.

Starting with v0.4, setup accepts the EXE you select without a list of approved sizes, names or hashes. It never searches for an EXE to run automatically. Different versions can work as long as the installer still supports the same options and installs the launcher in the same place.

## Controls

Use Steam Input's **Gamepad** layout. Click the right stick (R3) to open Settings. Use the bumpers to switch tabs, A to confirm and B to go back. Use the touchscreen in the launcher.

For a new preferences file the helper selects Xbox button names and adds R3 to **Open Settings**, keeping Esc and F1. It leaves other bindings to Reloaded. If existing preferences were kept, use **Settings → Controls** in the game to set those options manually. Avoid adding a keyboard layout on top of the gamepad controls.

## What it changes

- Copies the installer into `~/Games/DigimonWorldReloaded/DeckSetup` and the disc pair into `~/Games/DigimonWorldReloaded/Source`. The originals stay in place.
- With Steam closed, backs up and edits the active user's `shortcuts.vdf` and Steam's `config/config.vdf`. It adds the installer through Proton 11, waits for Steam to finish, then changes that same entry to the launcher. This keeps the same Proton prefix. No Target or Start In paths to type.
- Writes a disc path and controller preferences only when the respective files are absent. Reloaded validates the disc itself. Saves live in the Proton prefix, separate from any emulator memory cards.
- The helper contains no game data, uploads no files and makes no direct web requests. Steam and the official launcher handle their own downloads and network activity. It doesn't use sudo, install a background service or modify SteamOS security.

## Recovery and backups

If interrupted, finish or close any open installer or launcher and run the helper again from Desktop Mode. If the launcher is missing, choose your setup EXE again. If it is already installed, setup can finish the shortcut without the EXE. A completed install is detected without creating another shortcut. If Steam restarted before opening the launcher, select **Play** on its library entry. If Steam says a game is running, close that game normally first.

The helper keeps dated Steam configuration backups under `~/Games/DigimonWorldReloaded/DeckSetup/backups`. These can contain private information. **Never share this folder or your Steam configuration.** If restoring is necessary, exit Steam completely and make a current backup first. Restoring older files can undo later library or settings changes. A `no-prior-shortcuts.txt` marker means no shortcuts file existed at that step.

Before removing a shortcut, back up your saves using **Settings → Game → Open the saves folder** in Reloaded. Removing a non-Steam shortcut may remove its prefix. Setup backups do not include your game progress.

## Technical checks

The script is Bash with embedded Python 3. It uses normal SteamOS tools including KDialog and Steam. The helper runs the selected EXE through Proton in silent mode. It expects the launcher under `AppData/Local/Programs/Digimon World Reloaded/Digimon World Reloaded Launcher.exe`. If the installer finishes without creating that file, setup stops before switching the shortcut to it. This is a compatibility check. It cannot tell you whether the program is safe.

| Required input | Bytes | Expected fingerprint |
| --- | ---: | --- |
| USA disc BIN | 381,771,936 | SHA-1 `5611645da66183e30d11fb6c11a2784ff47e1fdb` |

The standalone desktop file contains the Python setup code as readable lines starting with `#|`. The short `Exec` command reads that code from the local file and checks its SHA-256 before passing it to the system Python interpreter. It never downloads another script. The embedded check catches damaged copies. It cannot authenticate a file that someone replaced entirely.

Review the file and compare it with `SHA256SUMS` **before** the first launch. Dolphin can add an `xdg-open` line and set the executable bit when you choose Continue. That changes the file hash on disk without changing the included Python code.

`Install-Reloaded.sh` remains the source for the shared installer logic and a fallback for terminal users. `build_desktop.py` packages its Python block and the MIT licence. From the project directory, run these checks on SteamOS.

```sh
sha256sum --check SHA256SUMS
desktop-file-validate Install-Reloaded.desktop
bash -n Install-Reloaded.sh
python3 -I -B build_desktop.py --check
python3 -I -B test_desktop.py
python3 -I -B test_helper.py
```

To regenerate the desktop file and checksums after a reviewed source change, run `python3 -I -B build_desktop.py`. The fixture tests use temporary directories and simulated Steam launches. On the Deck, `bash Install-Reloaded.sh --check` checks the Steam layout and Proton availability without writing anything.

## Test coverage

For **v0.4.0-beta.1**, the build checks and simulated install tests passed on Windows and SteamOS. Tests cover choosing a renamed or mixed-case EXE, cancelling before setup, replacing an interrupted copy, resuming after setup without the EXE and preserving existing preferences and saves. On the Deck, the KDE picker displayed both test filenames and filtered out a non-EXE. Both entry points passed read-only checks on the existing Steam library. A full fresh v0.4 install and future installer versions remain untested.

The earlier v0.3 beta was tested on one Steam Deck running SteamOS 3.9.10 in Desktop Mode with Proton 11 already installed. Dolphin opened a standalone copy without an executable bit after **Continue**. Setup protected an existing install. In a separate clean test, it accepted the official installer and USA disc, restarted Steam and opened the launcher. Opening the helper again left the shortcut and preferences unchanged. The launcher downloaded Reloaded 1.4.9 and the game reached the title screen. R3 opened Settings and the D-pad and A worked there through Steam's virtual gamepad.

On an existing install the official launcher updated the game from 1.4.7 to 1.4.11 while retaining saves and controls. The owner confirmed physical controls on that original install. Physical gameplay, Gaming Mode and a save/load cycle still need testing on v0.4. Installing Proton when missing remains untested. Other discs, third-party Steam clients and modified Steam configurations are outside current test coverage.

## Licence

The MIT licence in `LICENSE` covers this independent helper, its tests and instructions only. Include the licence when redistributing the helper. All rights in the game, launcher, installer and original PlayStation title remain with their respective owners. This project is unaffiliated with the game developers, Valve and Bandai Namco.

AI helped me write and test this helper and clarify these instructions. If something doesn't make sense, please ask.

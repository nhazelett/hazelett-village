# Hazelett Village

A family co-op game built with **Godot 4.6.1 stable** and GDScript. Use the standard editor and matching 4.6.1 export templates. The version is pinned for the project.

## Open the project

Import `game/project.godot` in the editor and press F5. On Windows, extract the whole `Hazelett-Village-Windows-x64` download into one folder.

| Double-click | What happens |
| --- | --- |
| Play 4 Local.bat | Opens four numbered windows in a 2x2 grid on the main screen. |
| Play 2 Local.bat | Opens Players 1 and 2 in the top two spaces. |
| Join Local.bat | Opens the lowest free player number in the newest active session. With no active session, it starts Player 1. |
| Open Logs.bat | Opens the logs folder and saves the newest session as `latest-session.zip`. You can do this while the game is running. |

Each Play starts a new session. Rejoining appends to that player's existing log. Logs are beside the executable in `logs/<session-start>/instance-N.log`. If that location is read-only, look in `%APPDATA%\Godot\app_userdata\Hazelett Village\logs`. Each line uses UTC and identifies the level and player number. The launcher passes `--instance=N` and `--autojoin` to each copy. Networking is scheduled for M1.3.

## Run the headless test

The tests live in `tests/`. GUT 9.6.1 is a development dependency. From the repository root, with Godot 4.6.1 on your PATH, run these commands in Bash (Git Bash on Windows).

```bash
git clone --branch v9.6.1 --depth 1 https://github.com/bitwes/Gut.git .gut
mkdir -p game/addons
cp -R .gut/addons/gut game/addons/
mkdir -p game/tests
cp -R tests/. game/tests/
godot --headless --path game --import
godot --headless --path game -s res://addons/gut/gut_cmdln.gd -gdir=res://tests -ginclude_subdirs -gexit
```

Repeat the test copy after editing a test. On each pull request, GitHub runs the suite on Linux, exports the Windows x64 release, and runs Play 2 Local headlessly on Windows. The Actions run holds the build, both instance logs, and their ZIP.

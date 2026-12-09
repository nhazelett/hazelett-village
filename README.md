# Hazelett Village

A family co-op game for up to eight players built with **Godot 4.6.1 stable** and GDScript. Use the standard editor and matching 4.6.1 export templates. The version is pinned for the project.

## Open the project

For Steam support, run `python tools/install_godotsteam.py` once from the repository root (Python 3). The Windows download already includes it. Import `game/project.godot` in the editor and press F5. On Windows, extract the whole `Hazelett-Village-Windows-x64` download into one folder.

| Double-click | What happens |
| --- | --- |
| Play 4 Local.bat | Opens four numbered windows in a 2x2 grid on the main screen. |
| Play 2 Local.bat | Opens Players 1 and 2 in the top two spaces. |
| Join Local.bat | Opens the lowest free player number in the newest active session. With no active session, it starts Player 1. |
| Open Logs.bat | Opens the latest session folder and selects the ZIP to send to Claude. |
| Update Game.bat | Installs the newest Windows build in Downloads into Documents\Hazelett Village\Game and refreshes the four desktop shortcuts. |

Play 4 Local starts one host and three clients on this PC. Each player looks over their own shoulder at the campfire. Move the mouse to look around, use WASD to walk relative to the camera, hold Shift to run, and press Space to jump. Esc releases the mouse and opens Resume and Quit to menu. The other players can keep playing while your menu is open. Closing the host returns the other players to their menus.

For manual play, start one copy per player with a distinct `--instance=1` through `--instance=8` and omit `--autojoin`. Enter a name, then choose Host in one window and Join in the others. Join Local fills the lowest free slot through Player 8. Extra windows reuse the same four screen positions. Each player number remembers its name. Local play uses `127.0.0.1` on UDP port 27463. The player number also supplies the stable identity, such as `local-2`.

Each Play starts a new log session. Rejoining appends to that player's existing log. Logs are beside the executable in `logs/<session-start>/instance-N.log`. If that location is read-only, look in `%APPDATA%\Godot\app_userdata\Hazelett Village\logs`. The logs include connections, player arrivals and departures, movement corrections, and remote calls. Movement updates are counted per peer every ten seconds alongside FPS and ping. Other remote calls are logged individually.

## Direct play with a Steam friend (v0.2.0)

Both players open Steam, sign in on separate accounts, and start the game. Choose **Online with Steam** from the menu. The host chooses **Host Online**, presses Esc, and copies the 17-digit Steam ID from the pause menu. The friend enters that ID and chooses **Join**. Local launchers continue to use loopback. Until Steam identity lands in M2.3, online guests use the first free numbered online slot. Local characters keep their own save records. For this test, rejoin in the same order to resume the same characters.

For a direct two-PC test, the executable also accepts `-- --steam-host` or `-- --steam-join=HOST_STEAM_ID`. These use the same menu actions.

The game uses GodotSteam 4.24 (Steamworks 1.65), the Godot 4.4+ GDExtension, with the standard Godot export templates. The installer pins the exact revision linked by the official listing. The Spacewar app ID is set in `NetTransport.STEAM_APP_ID`. [Official Godot listing](https://godotengine.org/asset-library/asset/2445) · [GodotSteam on Codeberg](https://codeberg.org/godotsteam/godotsteam)

## The family world

The host saves everyone's position and facing direction every minute and when it closes the world. Returning players use the same numbered window to resume. The name entered in the menu is the name recorded for that visit.

On Windows the save is in `%APPDATA%\Godot\app_userdata\Hazelett Village\worlds\hazelett`. The previous good snapshot is `world.json.bak`. Open Logs copies the world save and its event history into the latest session and its ZIP. Open `How to play.txt` beside the game for the controls and the one-file troubleshooting instructions. [Event log format](docs/event-log.md)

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
godot --headless --path game --script res://tests/network/run_session.gd
```

Repeat the test copy after editing a test. On each pull request and each push to main, GitHub runs the suite on Linux, exports the Windows x64 release, and checks two- and eight-player launches, the support ZIP and Update Game on Windows. CI exercises both four and eight players across a host restart. The eight-player host log records the peak CPU-side frame time and total outgoing ENet bytes per second over ten seconds at full occupancy. The Linux network test also measures average host process CPU milliseconds per frame from user and kernel CPU time during twelve seconds of movement. The Actions run holds the build and verification logs.

For an exported Windows build, `tests/windows/Play 8 Local.bat "path to build"` starts eight headless copies for a smoke test. The family launcher stays at four windows.

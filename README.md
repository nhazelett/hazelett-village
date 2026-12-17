# Hazelett Village

A family co-op game for up to eight players. Development has moved to **Unreal Engine 5.9**. Start with the [Unreal build and play instructions](unreal/README.md). The first playable port is a local Campfire test. The full village and online game remain available in the original build.

## Original Godot game

The instructions below cover the original game built with **Godot 4.6.1 stable** and GDScript. Use the standard editor and matching 4.6.1 export templates. The version is pinned for the project.

From the title screen, choose **More → Cabin kit gallery** to inspect the wood pieces or see a cabin at dusk. Drag to orbit and scroll to zoom.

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

For manual play, start one copy per player with a distinct `--instance=1` through `--instance=8` and omit `--autojoin`. Under **More**, select **Local play**. Go back and click **Play** in one window and **Join** in the others. Each player chooses their name and color on first play. Join Local fills the lowest free slot through Player 8. Extra windows reuse the same four screen positions. Each player number remembers its name. Local play uses `127.0.0.1` on UDP port 27463. The player number also supplies the stable identity, such as `local-2`.

Each Play starts a new log session. Rejoining appends to that player's existing log. Logs are beside the executable in `logs/<session-start>/instance-N.log`. If that location is read-only, look in `%APPDATA%\Godot\app_userdata\Hazelett Village\logs`. The logs include connections, player arrivals and departures, movement corrections, and remote calls. Every ten seconds, each connected copy logs per-peer round-trip ping, incoming movement packet loss and host corrections. Ping uses echoed timestamps and excludes the time spent waiting to send the echo. Loss counts missing sequence numbers in the incoming 20 Hz movement stream. Other remote calls are logged individually.

With a fence selected, click the first and last posts or hold and drag. The preview shows the whole run and its wood cost. Aim a gate at an existing fence to swap it and recover that fence’s wood.

## Play online with Steam friends (v0.6.39)

Sign in to Steam and open Hazelett Village. Choose **Play** to open your world for up to eight people, including you. Your Steam friends choose **Join**, then click your world’s name. **Refresh** checks again. To invite someone, press Esc and choose **Invite Steam friends**. With the game running, a friend can also accept an invitation or use Steam’s **Join Game**. Having everyone open the game first avoids Steam launching Spacewar for the shared test app ID.

The browser checks friends’ lobby presence, the family tag and the exact game version. Invites require the same family tag, build, and friendship with the advertised host. After entering a lobby, the game checks that Steam identifies that friend as its owner before opening a game connection. If the builds differ, both players should install the same build. Local launchers still start ENet. Online players can join in any order. The host looks up each character by its Steam account. Your player card starts with your Steam name. Choose a color on first play. Open **Settings → Edit player card** to change either later.

`-- --steam-host` opens a friends-only world. `-- --steam-join=HOST_STEAM_ID` resolves the friend’s lobby. The game also accepts Steam’s `+connect_lobby LOBBY_ID` startup argument.

The game uses GodotSteam 4.24 (Steamworks 1.65), the Godot 4.4+ GDExtension, with the standard Godot export templates. The installer pins the exact revision linked by the official listing. The Spacewar app ID is set in `NetTransport.STEAM_APP_ID`. [Official Godot listing](https://godotengine.org/asset-library/asset/2445) · [GodotSteam on Codeberg](https://codeberg.org/godotsteam/godotsteam)

## Simulate a home connection

For developer testing, add `-- --internet-shim=150` to each game process. The number sets the added round-trip latency in milliseconds (100–200, default 150 with `--internet-shim`). Each direction adds half that delay, up to 20 ms of jitter, and 2% simulated loss. Reliable traffic stays ordered and a lost reliable packet incurs a retransmission delay. Ordinary launches use the native transport directly.

Remote characters draw 100 ms behind the incoming snapshots. Your own character responds immediately. If a guest loses their connection, they can join the same host again at their last confirmed position. If the host disconnects unexpectedly, guests return to the menu with “Host left the world.”

## The family world

The host saves everyone's position and facing direction every minute and when it closes the world. Online players resume with the same Steam account, even after a rename or a change in join order. Local players resume with the same numbered window. Returning online players get their previous color when its slot is free.

On Windows the save is in `%APPDATA%\Godot\app_userdata\Hazelett Village\worlds\hazelett`. On first opening an older world, the host upgrades the save to version 9 and backs up the previous good save. The player layer preserves placement edits, harvest damage, regrowth deadlines and the shared stockpile. Local characters keep their `local-N` records. The old `online-slot-N` records stay in the file for reference. Version 1 seats had no account information, so an account with only a legacy seat starts at the campfire once. Version 2 Steam characters keep their existing saved positions. Later saves keep the previous good snapshot in `world.json.bak`. Open Logs copies the world save and its event history into the latest session and its ZIP. Open `How to play.txt` beside the game for the controls and the one-file troubleshooting instructions. [Event log format](docs/event-log.md)

Stand near a pine or boulder and look for the pale gold outline. Click once or press E once to keep swinging at that object. Move, jump, click or press E again to stop. Everyone starts with a crude stone axe and pick. Wood and stone go straight to the shared stockpile. The HUD and the crate by the fire both show its current contents. Trees and boulders regrow after 20 minutes of village play by default. Press E beside an outlined fallen stick or loose stone for one wood or stone. Loose items return after 10 minutes of village play.

The HUD shows the number and name of the sector under your feet. The campfire sits in Sector 1, Campfire Clearing. [World layers and DM drops](docs/world-layers.md)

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

Run the impaired four-player smoke from the same shell with `HV_TEST_PLAYERS=4 HV_TEST_STEAM_WIRE=1 godot --headless --path game --script res://tests/network/run_session.gd -- --internet-shim=150`. It prints the measured average ping, observed loss, and correction count, then checks the results in each instance log.

Repeat the test copy after editing a test. On each pull request and each push to main, GitHub runs the suite on Linux, exports the Windows x64 release, and checks two- and eight-player launches, the support ZIP and Update Game on Windows. CI exercises both four and eight players across a host restart. The eight-player host log records the peak CPU-side frame time and total outgoing ENet bytes per second over ten seconds at full occupancy. The Linux network test also measures average host process CPU milliseconds per frame from user and kernel CPU time during twelve seconds of movement. The Actions run holds the build and verification logs.

For an exported Windows build, `tests/windows/Play 8 Local.bat "path to build"` starts eight headless copies for a smoke test. The family launcher stays at four windows.

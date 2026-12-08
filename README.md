# Hazelett Village

A family co-op game built with **Godot 4.6.1 stable** and GDScript. Use the standard editor and matching 4.6.1 export templates. The version is pinned for the project.

## Open the project

Import `game/project.godot` in the editor and press F5 to run the project. The M1.1 build opens a window titled Hazelett Village. On Windows, extract the PR's `Hazelett-Village-Windows-x64` download and double-click `Hazelett Village.exe`.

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

Repeat the test copy after editing a test. On each pull request, GitHub runs the suite on Linux, exports the Windows x64 release, and starts the exported file headlessly on Windows. The Actions run holds the build and verification logs.

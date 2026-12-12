"""Build an offline HTML copy of the stand-in walk. No native extensions or game profile."""
from base64 import b64encode
from pathlib import Path
import re
import shutil
import subprocess

root = Path(__file__).resolve().parents[2]
project = root / "game"
work = root / "browser-work"
out = root / "browser-export"
work.mkdir()
out.mkdir()


def copy(path):
    source = (root if path.startswith("tests/") else project) / path
    dest = work / path
    if dest.exists():
        return
    dest.parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(source, dest)
    if dest.suffix in {".gd", ".tscn"}:
        for ref in re.findall(r'res://([\w./-]+\.(?:gdshader|gd|glb|json|tscn))"', dest.read_text()):
            # Dynamic art references are not used by the block study.
            if ref.endswith(".glb") and 'preload("res://' + ref + '")' not in dest.read_text():
                continue
            copy(ref)


copy("tests/market/walk.tscn")
for data in (project / "world/data").rglob("*.json"):
    copy(data.relative_to(project).as_posix())
# The shared story and event types reference the logging singleton. This
# isolated walk only prints diagnostics. No native log paths, peers or saves.
(work / "console.gd").write_text('''extends Node
var sink = self
func write_line(level, words):
    print(level, " ", words)
''')
config = (project / "project.godot").read_text()
config = config.split("[steam]")[0].replace('config/name="Hazelett Village"', 'config/name="Market Walk Browser"')
config = config.replace('run/main_scene="res://main.tscn"', 'run/main_scene="res://tests/market/walk.tscn"')
config = re.sub(r'(?s)\[autoload\].*?\[debug\]', '[autoload]\nSessionLog="*res://console.gd"\n\n[debug]', config)
(work / "project.godot").write_text(config)
(work / "export_presets.cfg").write_text('''[preset.0]
name="Web"
platform="Web"
runnable=true
export_filter="all_resources"
include_filter="world/data/*.json,world/data/drops/*.json,world/data/chains/*.json,world/data/requests/*.json,art/meshy/creatures/variants.json"
exclude_filter=""

[preset.0.options]
variant/extensions_support=false
variant/thread_support=false
vram_texture_compression/for_desktop=true
vram_texture_compression/for_mobile=false
html/export_icon=false
progressive_web_app/enabled=false
''')
# Pointer capture requires a click in browsers. Keep Esc available to release it.
scene = work / "tests/market/walk.gd"
src = scene.read_text().replace('Input.mouse_mode = Input.MOUSE_MODE_CAPTURED\n\tenabled = true',
    'print("WALK_READY")\n\tenabled = true')
src = src.replace('if event is InputEventMouseMotion and not aerial:', '''if event is InputEventMouseButton and event.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if event is InputEventMouseMotion and not aerial and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:''')
src = src.replace("KEY_ESCAPE: get_tree().quit()", "KEY_ESCAPE: Input.mouse_mode = Input.MOUSE_MODE_VISIBLE")
src = src.replace("reveal the Mayor's plan", "reveal the Mayor's plan    Click to look around")
src = src.replace('Esc exit', 'Esc release mouse')
src = src.replace('revealed = layout.unveil()', 'revealed = layout.unveil()\n\t\t\t\t\tprint("WALK_REVEAL ", revealed)')
src = src.replace('aerial = not aerial', 'aerial = not aerial\n\t\t\t\tprint("WALK_MAP ", aerial, " z=", traveller.position.z)')
src = src.replace('evening = not evening', 'evening = not evening\n\t\t\t\tprint("WALK_DUSK ", evening)')
scene.write_text(src)
assert 'print("WALK_READY")' in src and "res://tests/market/walk.tscn" in config
for args in [["--import"], ["--export-release", "Web", str(out/"walk.html")]]:
    subprocess.run(["godot", "--headless", "--path", str(work), *args], check=True)
page = Path(__file__).with_name("walk.html").read_text()
# Godot's optional PWA update probe calls getRegistration() even on file:
# where service workers cannot run. Only run that probe on HTTP(S) origins.
loader = (out/"walk.js").read_text()
loader = re.sub(r"""["']serviceWorker["']\s*in\s*navigator\b""",
                r"""(location.protocol!=="file:"&&"serviceWorker" in navigator)""", loader)
print("Web origin guards:", loader.count('location.protocol!=="file:"'))
page = page.replace("@JS@", loader.replace("</script>", r"<\/script>"))
for suffix in ("wasm", "pck"):
    data = (out/("walk."+suffix)).read_bytes()
    print("Bundled", suffix, len(data))
    page = page.replace("@"+suffix.upper()+"@", b64encode(data).decode("ascii"))
(out/"Market-Walk.html").write_text(page)

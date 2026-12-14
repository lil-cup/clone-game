"""Экспорт Godot с проверяемым комплектом ресурсов для PWA."""
import base64
import hashlib
import json
from pathlib import Path
import shutil
import subprocess

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT.parent / "clone-game-web"
GODOT = "/Applications/Godot.app/Contents/MacOS/Godot"


def main():
    subprocess.run([GODOT, "--headless", "--path", str(ROOT), "--export-release",
                    "Web", str(OUT / "index.html")], check=True)
    names = ["index.html", "index.js", "index.wasm", "index.pck", "index.offline.html",
             "index.audio.worklet.js", "index.audio.position.worklet.js",
             "index.icon.png", "index.apple-touch-icon.png", "index.manifest.json",
             "index.144x144.png", "index.180x180.png", "index.512x512.png"]
    for name in ("splash-mobile.webp", "splash-desktop.webp"):
        shutil.copyfile(ROOT / "web" / name, OUT / name)
        names.append(name)
    assets = {}
    for name in names:
        digest = hashlib.sha256((OUT / name).read_bytes()).digest()
        assets[name] = "sha256-" + base64.b64encode(digest).decode()
    source = (ROOT / "web/service_worker.js").read_text()
    manifest = json.dumps(assets, indent=2)
    version = hashlib.sha256((manifest + source).encode()).hexdigest()[:24]
    worker = f'const BUILD_ID = "{version}";\nconst ASSETS = {manifest};\n{source}'
    (OUT / "index.service.worker.js").write_text(worker)
    print("PWA", version)


if __name__ == "__main__":
    main()

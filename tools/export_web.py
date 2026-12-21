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
    # Godot 4.7 создаёт свой AudioContext внутри загрузчика. Подключаем
    # контекст заставки до расчёта хешей, не меняя глобальный API браузера.
    loader = OUT / "index.js"
    script = loader.read_text()
    constructor = "new(window.AudioContext||window.webkitAudioContext)(opts)"
    if script.count(constructor) != 1:
        raise RuntimeError("Изменился загрузчик Godot. Проверь создание AudioContext.")
    # In landscape the rotated canvas swaps viewport axes. Invert that rotation
    # for Godot's shared mouse/touch coordinates, including high-DPI screens.
    size = "width=Math.floor(window.innerWidth*scale);height=Math.floor(window.innerHeight*scale)"
    point = "return[x,y]},onKeyEvent:"
    if script.count(size) != 1 or script.count(point) != 1:
        raise RuntimeError("Проверь размер холста и координаты ввода в загрузчике Godot.")
    script = script.replace(size, size + ";if(window.pandaTurn){[width,height]=[height,width]}")
    script = script.replace(point, (
        "if(window.pandaTurn){const u=(evt.clientX-rect.x)/rect.width;"
        "const v=(evt.clientY-rect.y)/rect.height;const c=GodotConfig.canvas;"
        "return window.pandaTurn>0?[v*c.width,(1-u)*c.height]:[(1-v)*c.width,u*c.height]}"
        + point))
    loader.write_text(script.replace(constructor, f"(window.pandaAudio ? window.pandaAudio.open(opts) : {constructor})"))
    names = ["index.html", "index.js", "index.wasm", "index.pck", "index.offline.html",
             "index.audio.worklet.js", "index.audio.position.worklet.js",
             "index.icon.png", "index.apple-touch-icon.png", "index.manifest.json",
             "index.144x144.png", "index.180x180.png", "index.512x512.png"]
    for name in ("splash-mobile.webp", "splash-desktop.webp"):
        shutil.copyfile(ROOT / "web" / name, OUT / name)
        names.append(name)
    # Версия учитывает и оболочку, и пакет даже при неизменном размере PCK.
    source = (ROOT / "web/service_worker.js").read_text()
    fingerprint = hashlib.sha256(source.encode())
    for name in names:
        fingerprint.update(hashlib.sha256((OUT / name).read_bytes()).digest())
    version = fingerprint.hexdigest()[:24]
    page = OUT / "index.html"
    html = page.read_text()
    if "__PANDA_BUILD__" not in html:
        raise RuntimeError("В сборке отсутствует метка версии")
    page.write_text(html.replace("__PANDA_BUILD__", version))
    assets = {}
    for name in names:
        digest = hashlib.sha256((OUT / name).read_bytes()).digest()
        assets[name] = "sha256-" + base64.b64encode(digest).decode()
    manifest = json.dumps(assets, indent=2)
    worker = f'const BUILD_ID = "{version}";\nconst ASSETS = {manifest};\n{source}'
    (OUT / "index.service.worker.js").write_text(worker)
    (OUT / "version.json").write_text(json.dumps({"build": version}) + "\n")
    print("PWA", version)


if __name__ == "__main__":
    main()

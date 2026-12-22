"""Gera e verifica o manifesto de precache do build Web."""
import argparse
import hashlib
import json
import re
from pathlib import Path

BUILD = Path(__file__).resolve().parents[1] / "build/web"
MARKER = re.compile(r"(\/\* WEB_ASSETS_START \*\/).*?(\/\* WEB_ASSETS_END \*\/)", re.S)
EXCLUDED = {"sw.js", "flutter_service_worker.js", ".last_build_id"}
VERSION = re.compile(r"(/\* WEB_VERSION_START \*/).*?(/\* WEB_VERSION_END \*/)", re.S)
MIME = {
    ".html": ["text/html"],
    ".js": ["application/javascript", "text/javascript", "application/x-javascript"],
    ".json": ["application/json", "text/json"],
    ".wasm": ["application/wasm"],
    ".png": ["image/png"],
    ".svg": ["image/svg+xml"],
    ".ttf": ["font/ttf", "application/x-font-ttf", "application/octet-stream"],
    ".otf": ["font/otf", "application/x-font-opentype", "application/octet-stream"],
    ".txt": ["text/plain", "application/octet-stream"],
    ".bin": ["application/octet-stream"],
    ".frag": ["application/octet-stream", "text/plain"],
    ".map": ["application/json", "application/octet-stream"],
}


def generate(build):
    worker = build / "sw.js"
    source = worker.read_text(encoding="utf-8-sig")
    manifest = []
    for file in sorted(build.rglob("*")):
        if not file.is_file():
            continue
        path = file.relative_to(build).as_posix()
        if path in EXCLUDED or file.suffix in {".map", ".symbols"}:
            continue
        types = MIME.get(file.suffix, ["application/octet-stream", "text/plain"])
        manifest.append({
            "path": path,
            "optional": path.startswith("assets/assets/catalogo/"),
            "types": types,
        })
    paths = {entry["path"] for entry in manifest}
    required = {"index.html", "flutter_bootstrap.js", "main.dart.js", "manifest.json"}
    if missing := required - paths:
        raise ValueError(f"Arquivos essenciais ausentes: {sorted(missing)}")
    generated, count = MARKER.subn(
        lambda match: f"{match[1]} {json.dumps(manifest, indent=2)} {match[2]}",
        source,
    )
    if count != 1:
        raise ValueError("Marcador do manifesto ausente ou duplicado")
    digest = hashlib.sha256()
    for entry in manifest:
        digest.update(entry["path"].encode())
        digest.update(hashlib.sha256((build / entry["path"]).read_bytes()).digest())
    digest.update(VERSION.sub(r"\1 null \2", generated).encode())
    generated, count = VERSION.subn(
        lambda match: f'{match[1]} "{digest.hexdigest()}" {match[2]}',
        generated,
    )
    if count != 1:
        raise ValueError("Marcador da versão ausente ou duplicado")
    worker.write_text(generated, encoding="utf-8")
    return check(build)


def check(build):
    match = MARKER.search((build / "sw.js").read_text(encoding="utf-8-sig"))
    if match is None:
        raise ValueError("Manifesto ausente")
    entries = json.loads(match[0].split("*/", 1)[1].rsplit("/*", 1)[0])
    if not entries:
        raise ValueError("Manifesto vazio")
    if missing := [entry["path"] for entry in entries if not (build / entry["path"]).is_file()]:
        raise ValueError(f"Assets do manifesto ausentes: {missing}")
    return len(entries)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="Verifica o manifesto sem regenerá-lo")
    args = parser.parse_args()
    count = check(BUILD) if args.check else generate(BUILD)
    print(f"Manifesto Web: {count} assets verificados.")

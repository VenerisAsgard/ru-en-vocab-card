#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
python3 - "$ROOT" <<'PY'
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile
import json
import sys

root = Path(sys.argv[1])
metadata_path = root / "metadata.json"
metadata = json.loads(metadata_path.read_text(encoding="utf-8"))
plugin = metadata.get("KPlugin", {})
plugin_id = plugin.get("Id")
version = plugin.get("Version")

if metadata.get("KPackageStructure") != "Plasma/Applet":
    raise SystemExit("metadata.json: KPackageStructure must be Plasma/Applet")
if not plugin_id or not version:
    raise SystemExit("metadata.json: KPlugin.Id and KPlugin.Version are required")
if metadata.get("X-Plasma-API-Minimum-Version") != "6.0":
    raise SystemExit("metadata.json: X-Plasma-API-Minimum-Version must be 6.0")
for required in ("contents/ui/main.qml", "contents/config/main.xml", "LICENSE"):
    if not (root / required).is_file():
        raise SystemExit(f"Required package file is missing: {required}")

output_dir = root / "dist"
output_dir.mkdir(exist_ok=True)
output = output_dir / f"{plugin_id}-{version}.plasmoid"
package_paths = [Path("metadata.json"), Path("contents"), Path("LICENSE")]

with ZipFile(output, "w", ZIP_DEFLATED, compresslevel=9) as archive:
    for item in package_paths:
        source = root / item
        if source.is_file():
            archive.write(source, item.as_posix())
        else:
            for path in sorted(source.rglob("*")):
                if path.is_file():
                    archive.write(path, path.relative_to(root).as_posix())

with ZipFile(output, "r") as archive:
    bad_member = archive.testzip()
    if bad_member:
        raise SystemExit(f"ZIP integrity check failed at {bad_member}")
    names = set(archive.namelist())
    if "metadata.json" not in names or "contents/ui/main.qml" not in names:
        raise SystemExit("ZIP layout is invalid: metadata.json and contents/ui/main.qml must be at archive root")
    if any(name.startswith(".git/") or "/.git/" in name for name in names):
        raise SystemExit("ZIP must not contain Git internals")

print(output)
PY

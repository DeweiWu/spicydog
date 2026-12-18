"""Generate SpicyDog's V1 catalog without executing contributed scripts."""
import json
import re
from pathlib import Path


def generate(root):
    scripts = []
    seen = set()
    for path in sorted((root / "plugins").rglob("*.user.js")):
        if (path.parent != root / "plugins" or path.is_symlink() or not path.is_file()
                or not re.fullmatch(r"[A-Za-z0-9_-]+\.user\.js", path.name)):
            raise ValueError(f"Invalid plugin path: {path}")
        if path.name.lower() in seen:
            raise ValueError(f"Duplicate plugin name: {path.name}")
        seen.add(path.name.lower())
        scripts.append({"script": f"plugins/{path.name}"})
    if not 1 <= len(scripts) <= 100:
        raise ValueError("Expected 1 to 100 plugins")
    catalog = {"version": 1, "name": "SpicyDog", "plugins": scripts}
    (root / "index.json").write_text(json.dumps(catalog, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    generate(Path.cwd())

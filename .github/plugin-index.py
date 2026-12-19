"""Generate SpicyDog's V1 catalog without executing contributed scripts."""
import json
import re
from pathlib import Path


ENGLISH = {
    "HN": ("Hacker News", "Browse top stories, scores and discussions."),
    "SSPai": ("SSPai", "Browse featured articles and open them in your default browser."),
    "AmbientNoise": ("Ambient Noise", "Mix rain, wind and other sounds or choose a preset."),
    "GmailRadar": ("Gmail Radar", "Copy verification codes and highlight mail from VIP senders."),
}


def cell(value):
    # Keep script metadata plain text inside GitHub Markdown tables.
    return re.sub(r"[^\w ,.:;!?，。！？、：-]", lambda m: f"&#{ord(m[0])};", value)


def update_readme(root, scripts, english):
    path = root / ("README.md" if english else "README.zh-CN.md")
    source = path.read_text(encoding="utf-8")
    start, end = "<!-- plugins:start -->", "<!-- plugins:end -->"
    if source.count(start) != 1 or source.count(end) != 1 or source.index(start) >= source.index(end):
        raise ValueError(f"Check plugin list markers in {path}")
    rows = ["| Plugin | What it does |" if english else "| 插件 | 功能 |", "| --- | --- |"]
    for entry in scripts:
        script = entry["script"]
        key = Path(script).name[:-len(".user.js")]
        header = (root / script).read_text(encoding="utf-8-sig").split("// ==/UserScript==", 1)[0]
        meta = dict(re.findall(r"^\s*//\s*@(name|description|name:en|description:en)[ \t]+(.+)$", header, re.M))
        name, desc = meta.get("name", key), meta.get("description", "—")
        if english:
            name, desc = ENGLISH.get(key, (name, desc))
            name, desc = meta.get("name:en", name), meta.get("description:en", desc)
        rows.append(f"| [{cell(name)}]({script}) | {cell(desc)} |")
    before, after = source.split(start)[0], source.split(end)[1]
    path.write_text(before + start + "\n\n" + "\n".join(rows) + "\n\n" + end + after, encoding="utf-8")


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
    for english in (True, False):
        update_readme(root, scripts, english)
    catalog = {"version": 1, "name": "SpicyDog", "plugins": scripts}
    (root / "index.json").write_text(json.dumps(catalog, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    generate(Path.cwd())

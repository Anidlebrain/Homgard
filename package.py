"""Build the self-contained Chinese launcher using an unmodified local installation."""
import argparse
import gzip
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import tempfile
import zipfile
from compression import zstd

import homgard as h
import tutorial

ROOT = h.ROOT
SRC = ROOT / "launcher"
RELEASE = ROOT / "release"
NAME = "Homgard-ZH-1.0.9-v1.2"
EXE = "Homgard-ZH.exe"


def sha(path):
    with path.open("rb") as f:
        return hashlib.file_digest(f, "sha256").hexdigest()


def read_table(name):
    def unique(pairs):
        if len(dict(pairs)) != len(pairs):
            raise ValueError(f"Duplicate key in {name}")
        return dict(pairs)
    return json.loads((ROOT / "text" / (name + ".json")).read_text(encoding="utf8"),
                      object_pairs_hook=unique)


def translation(game):
    original = game / "Homgard.pck"
    source = (SRC / "Launcher.cs").read_text(encoding="utf8")
    if sha(original).upper() != re.search(r'PckHash="([A-F0-9]+)"', source)[1]:
        raise ValueError("Expected Homgard Steam build 26991761")
    pack = h.Pack(original)
    rows = h.check_source(pack)
    zh, issues = h.load_translations(rows, h.ZH)
    if len(zh) != 834 or issues:
        raise ValueError((len(zh), issues))
    stories = {hashlib.sha256(k.encode()).hexdigest(): [v["body"], v["source"]]
               for k, v in json.loads(h.localized(pack, zh)).items()}

    tables = read_table("scripts")
    tables["main"] = {**tutorial.TUTORIAL, 394: tables["ui/ui_world"]["188"]}
    tables["ui/tutorial/intro"] = {**tutorial.OPENING, 63: tables["audio/audio"]["44"]}
    tables["ui/tutorial/ui_tut_skip_button"] = {}
    for page in ("intro_overlay", "story_node"):
        tables["ui/tutorial/" + page] = read_table(page)
    scripts = {}
    shortcuts = read_table("shortcuts")
    # All readers of a display name must agree with the tooltip table.
    # The lower-case InputMap actions and node paths must stay unchanged.
    shortcut_users = {"main", "ui/help_panel", "ui/ui_button", "ui/ui_world",
                      "ui/tutorial/intro", "ui/tutorial/intro_overlay",
                      "ui/tutorial/story_node", "ui/tutorial/ui_tut_skip_button"}
    for stem, table in tables.items():
        key = stem + ".gdc"
        edits = {int(i): text for i, text in table.items()}
        blob = pack.get(key)
        raw = zstd.decompress(blob[12:])
        if stem in shortcut_users:
            for i, kind, a, b, s in tutorial.consts(raw):
                if kind == 4 and s in shortcuts:
                    edits[i] = shortcuts[s]
        tutorial.replace_text(blob, edits)
        scripts[key] = [[a, b, edits[i]] for i, kind, a, b, s in tutorial.consts(raw) if i in edits]

    scenes = {}
    for stem, table in read_table("scenes").items():
        remap = pack.get(stem + ".tscn.remap").decode()
        path = re.search(r'path="res://([^"]+\.scn)"', remap)[1]
        if path not in pack.idx:
            raise ValueError(path)
        scenes[stem] = {"path": path, "values": table}
    places = read_table("map")
    original_map = pack.obj("map_data")
    def flatten(data):
        return {(a,b,c): v for a,group in data.items() for b,area in group.items()
                for c,v in area.items()}
    names = flatten(places)
    if (len(names) != 965 or names.keys() != flatten(original_map).keys()
            or not all(h.HAN.search(v) for v in names.values())):
        raise ValueError("Map ID or name mismatch")
    print(f"{len(names)} locations, {len(stories)} stories, {sum(map(len, scripts.values()))} strings in "
          f"{len(scripts)} scripts, {sum(len(s['values']) for s in scenes.values())} scene strings")
    overlays = {key: (SRC / (key+".gd")).read_text(encoding="utf8")
                for key in ("rules", "memories", "skip", "speed")}
    return dict(stories=stories, scripts=scripts, scenes=scenes, places=places, overlays=overlays)


def build(game, verify):
    data = translation(game)
    compiler = Path(os.environ["WINDIR"]) / "Microsoft.NET/Framework64/v4.0.30319/csc.exe"
    RELEASE.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(dir=ROOT) as folder:
        tmp = Path(folder)
        payload = tmp / "zh.gz"
        payload.write_bytes(gzip.compress(json.dumps(data, ensure_ascii=False,
                            separators=(",", ":")).encode(), mtime=0))
        exe = tmp / EXE
        subprocess.run([compiler, "/nologo", "/target:winexe", "/platform:x64", "/optimize+",
                        "/codepage:65001", "/out:" + str(exe), "/r:System.Windows.Forms.dll",
                        "/r:System.Drawing.dll", f"/resource:{payload},translation",
                        f"/resource:{SRC / 'build.gd'},builder", f"/resource:{SRC / 'test.gd'},checker",
                        SRC / "Launcher.cs"], check=True)
        if verify:
            subprocess.run([exe, "--prepare-only", game], check=True)
        archive = tmp / (NAME + ".zip")
        with zipfile.ZipFile(archive, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
            z.writestr(EXE, exe.read_bytes())
            for guide in ("使用说明.txt", "游戏规则.txt"):
                text = (ROOT / "docs" / guide).read_text(encoding="utf-8-sig")
                z.writestr(guide, text.replace("\n", "\r\n").encode("utf-8-sig"))
        with zipfile.ZipFile(archive) as z:
            if z.testzip() is not None:
                raise ValueError("Archive verification failed")
        checksum = sha(archive) + "  " + archive.name + "\n"
        archive.replace(RELEASE / archive.name)
        (RELEASE / "SHA256SUMS.txt").write_text(checksum, encoding="ascii", newline="\n")
        print(checksum)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--game", type=Path, default=os.environ.get("HOMGARD_GAME"))
    parser.add_argument("--verify", action="store_true", help="Build and test the PCK in a temporary directory")
    args = parser.parse_args()
    if not args.game:
        parser.error("Specify --game or set HOMGARD_GAME")
    build(args.game.resolve(), args.verify)

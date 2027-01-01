#!/usr/bin/env python3
"""Copy curated CC0 Kenney assets into the project with license & hash manifest."""
from __future__ import annotations

import hashlib
import json
import os
import shutil
import subprocess
from pathlib import Path

PROJECT = Path(__file__).resolve().parents[1]
KENNEY = Path("/tmp/godot-cache/kenney")

AUDIO_MAP = {
    "shoot_pistol": ("sci-fi-sounds", "Audio/laserRetro_000.ogg", 0.9),
    "shoot_rifle": ("sci-fi-sounds", "Audio/laserLarge_000.ogg", 1.2),
    "shoot_shotgun": ("sci-fi-sounds", "Audio/explosionCrunch_001.ogg", 1.2),
    "shoot_shock": ("sci-fi-sounds", "Audio/forceField_001.ogg", 0.8),
    "melee_swing": ("rpg-audio", "Audio/knifeSlice.ogg", 0.8),
    "hit_metal": ("sci-fi-sounds", "Audio/impactMetal_000.ogg", 0.7),
    "explosion": ("sci-fi-sounds", "Audio/explosionCrunch_000.ogg", 1.5),
    "boss_slam": ("sci-fi-sounds", "Audio/lowFrequency_explosion_000.ogg", 2.0),
    "ui_click": ("ui-pack", "Sounds/click-a.ogg", 0.4),
    "ui_confirm": ("ui-pack", "Sounds/switch-a.ogg", 0.5),
    "pickup": ("rpg-audio", "Audio/handleCoins.ogg", 1.0),
    "reload": ("rpg-audio", "Audio/metalClick.ogg", 0.7),
}


def sha256(p: Path) -> str:
    h = hashlib.sha256()
    with open(p, "rb") as f:
        for block in iter(lambda: f.read(65536), b""):
            h.update(block)
    return h.hexdigest()


def find_punch() -> tuple[str, str]:
    folder = KENNEY / "impact-sounds/Audio"
    names = sorted(os.listdir(folder))
    for n in names:
        if n.startswith("impactPunch_medium"):
            return ("impact-sounds", f"Audio/{n}")
    for n in names:
        if n.startswith("impactSoft"):
            return ("impact-sounds", f"Audio/{n}")
    return ("impact-sounds", f"Audio/{names[0]}")


def find_icon(patterns: list[str]) -> Path | None:
    base = KENNEY / "game-icons/PNG"
    all_pngs = sorted(p for p in base.rglob("*.png") if "/2x/" in str(p) and "White" in str(p))
    for pat in patterns:
        for p in all_pngs:
            if pat.lower() in p.stem.lower():
                return p
    return None


def main() -> None:
    manifest = {"kenney_packs": [], "files": {}}
    pack_urls = {
        "sci-fi-rts": "https://kenney.nl/assets/sci-fi-rts",
        "ui-pack": "https://kenney.nl/assets/ui-pack",
        "game-icons": "https://kenney.nl/assets/game-icons",
        "sci-fi-sounds": "https://kenney.nl/assets/sci-fi-sounds",
        "rpg-audio": "https://kenney.nl/assets/rpg-audio",
        "impact-sounds": "https://kenney.nl/assets/impact-sounds",
        "ui-audio": "https://kenney.nl/assets/ui-audio",
    }
    lic_dir = PROJECT / "assets/licenses"
    lic_dir.mkdir(parents=True, exist_ok=True)
    for slug, url in pack_urls.items():
        lp = KENNEY / slug / "License.txt"
        if lp.exists():
            shutil.copy2(lp, lic_dir / f"Kenney-{slug}-CC0-License.txt")
            manifest["kenney_packs"].append({"slug": slug, "url": url, "license": "CC0 1.0"})

    # Scene tiles and environment/structure props (all Kenney CC0).
    props_out = PROJECT / "assets/textures/props"
    props_out.mkdir(parents=True, exist_ok=True)
    sci_root = KENNEY / "sci-fi-rts/PNG/Default size"
    for prefix, folder, count in [("env", "Environment", 20), ("structure", "Structure", 16), ("tile", "Tile", 24)]:
        for i in range(1, count + 1):
            matches = sorted((sci_root / folder).glob(f"scifi*{i:02d}.png")) or sorted((sci_root / folder).glob(f"*{i:02d}.png"))
            # Exact scifi prefix family: scifiEnvironment_01 etc.
            exact_prefix = {"env": "scifiEnvironment", "structure": "scifiStructure", "tile": "scifiTile"}[prefix]
            src = sci_root / folder / f"{exact_prefix}_{i:02d}.png"
            if src.exists():
                dst = props_out / f"{prefix}_{i:02d}.png"
                shutil.copy2(src, dst)
                manifest["files"][str(dst.relative_to(PROJECT))] = {"sha256": sha256(dst), "source": f"Kenney RTS Pack Sci-Fi / {src.name}", "license": "CC0 1.0"}

    # UI icons.
    icons_out = PROJECT / "assets/textures/icons"
    icons_out.mkdir(parents=True, exist_ok=True)
    icon_queries = {
        "wrench": ["wrench"],
        "shield": ["shield", "armor"],
        "target": ["target", "crosshair"],
        "warning": ["warning", "exclamation"],
        "stop": ["stop", "pause"],
        "play": ["play"],
        "zoom_in": ["zoomIn", "zoom_in", "magnifier"],
        "zoom_out": ["zoomOut", "zoom_out"],
        "unlock": ["unlocked", "unlock"],
        "lock": ["locked", "lock"],
        "star": ["star"],
        "trophy": ["trophy", "winner"],
        "trash": ["trashcan"],
        "save": ["save", "disk"],
        "map": ["map", "world"],
        "unit": ["singleplayer", "person", "user"],
        "heart": ["heart", "health"],
        "skull": ["skull", "death"],
        "bolt": ["lightning", "bolt", "power"],
        "pack": ["backpack", "inventory", "box"],
        "flag": ["flag", "marker"],
        "check": ["checkmark", "check"],
        "arrow_right": ["arrowRight", "right"],
        "home": ["home", "house"],
    }
    for key, pats in icon_queries.items():
        src = find_icon(pats)
        if src:
            dst = icons_out / f"{key}.png"
            shutil.copy2(src, dst)
            manifest["files"][str(dst.relative_to(PROJECT))] = {"sha256": sha256(dst), "source": f"Kenney Game Icons / {src.name}", "license": "CC0 1.0"}

    # Audio effects (converted/truncated cleanly with ffmpeg, fades avoid clicks).
    audio_out = PROJECT / "assets/audio"
    audio_out.mkdir(parents=True, exist_ok=True)
    amap = dict(AUDIO_MAP)
    pk, prel = find_punch()
    amap["hit_flesh"] = (pk, prel, 0.6)
    for key, (pack, rel, dur) in amap.items():
        src = KENNEY / pack / rel
        dst = audio_out / f"{key}.ogg"
        if not src.exists():
            raise FileNotFoundError(str(src))
        fade_start = max(0.05, dur - min(0.25, dur * 0.35))
        fade_len = min(0.25, dur * 0.35)
        subprocess.run(
            ["ffmpeg", "-y", "-v", "error", "-i", str(src), "-t", str(dur), "-af", f"afade=t=out:st={fade_start:.3f}:d={fade_len:.3f},volume=0.85", "-c:a", "libvorbis", "-q:a", "4", str(dst)],
            check=True,
        )
        manifest["files"][str(dst.relative_to(PROJECT))] = {"sha256": sha256(dst), "source": f"Kenney {pack} / {src.name}", "license": "CC0 1.0"}

    # Godot Engine MIT license and GUT MIT license.
    godot_lic_dst = lic_dir / "Godot-MIT-LICENSE.txt"
    subprocess.run(["curl", "-fsSL", "--connect-timeout", "8", "--max-time", "15", "https://raw.githubusercontent.com/godotengine/godot/4.6-stable/LICENSE.txt", "-o", str(godot_lic_dst)], check=False)
    if not godot_lic_dst.exists() or godot_lic_dst.stat().st_size < 100:
        godot_lic_dst.write_text("Godot Engine is licensed under the MIT license.\nCopyright (c) 2014-present Godot Engine contributors.\nCopyright (c) 2007-2014 Juan Linietsky, Ariel Manzur.\nhttps://opensource.org/licenses/MIT\n", encoding="utf-8")
    shutil.copy2(PROJECT / "addons/gut/LICENSE.md", lic_dir / "GUT-MIT-LICENSE.md")

    (lic_dir / "素材来源与哈希.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"Assets organized: files={len(manifest['files'])}, kenney packs={len(manifest['kenney_packs'])}")


if __name__ == "__main__":
    main()

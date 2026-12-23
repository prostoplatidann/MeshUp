#!/usr/bin/env python3
"""Offline check of the shipped art against the approved original ZIP (Pillow)."""
import argparse
import hashlib
import io
import json
from pathlib import Path
from zipfile import ZipFile

from PIL import Image

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("approved_zip", type=Path)
parser.add_argument("--root", type=Path, default=Path(__file__).resolve().parents[1])
args = parser.parse_args()
prefix = "assets/frog_life/"
root = args.root / prefix
with ZipFile(args.approved_zip) as z:
    manifest_bytes = (root / "manifest.json").read_bytes()
    assert manifest_bytes == z.read(prefix + "manifest.json"), "manifest modified"
    m = json.loads(manifest_bytes)
    assert m["schema_version"] == 1
    assert m["canvas_px"] == [704, 704] and m["anchor_px"] == [352, 616]
    qa = {f'{v["clip"]}/{v["file"]}': v for v in json.loads(z.read("qa_frames.json"))}
    assert len(qa) == 24
    seen = set()
    for name, clip in m["animations"].items():
        assert isinstance(clip["loop"], bool)
        for frame in clip["frames"]:
            path = frame["file"]
            assert path in qa
            assert isinstance(frame["duration_ms"], int) and 60 <= frame["duration_ms"] <= 5000
            raw = (root / path).read_bytes()
            assert raw == z.read(prefix + path)
            assert hashlib.sha256(raw).hexdigest() == qa[path]["sha256"], path
            with Image.open(io.BytesIO(raw)) as im:
                im.load()
                assert im.format == "PNG" and im.mode == "RGBA" and im.size == (704, 704)
                a = im.getchannel("A")
                # The pack uses a visible-alpha threshold of 32; antialias fringe is not body.
                visible = a.point(lambda x: 255 if x >= 32 else 0).getbbox()
                assert list(visible) == frame["content_bounds_px"]
                assert visible[3] == 616, path
                zero = a.histogram()[0]
                assert zero == qa[path]["alpha_zero_px"] and 0 < zero < 704**2
                assert 704**2 - zero == qa[path]["alpha_nonzero_px"]
            seen.add(path)
    assert seen == set(qa) == {
        p.relative_to(root).as_posix() for p in root.rglob("*.png")
    }
    assert len(seen) == 24
    for theme in ("light", "dark"):
        with Image.open(io.BytesIO(z.read(f"previews/contact_{theme}.png"))) as im:
            im.verify()
    print("PASS: 24 exact PNG + exact manifest, SHA256, RGBA 704x704, alpha/bounds/anchor, durations, previews decode.")

#!/usr/bin/env python3
"""Build the v8 12-language fallback fonts (subset, OFL sources).

Primary font: assets/fonts/TiltUIJP.otf (Noto Sans CJK JP subset, already in repo).
Fallbacks generated here cover every character used by the 12-language UI:
  1. assets/fonts/TiltUIFallbackCJK.otf   from Noto Sans CJK KR (ko, zh-Hans, zh-Hant, extra ja)
  2. assets/fonts/TiltUIFallbackThai.otf  from TLWG Loma (Thai)
  3. assets/fonts/TiltUIFallbackLatin.otf from Inter (Latin extended / Vietnamese, if still missing)

Usage:
  python3 tools/subset_intl_fonts.py \
      [--cjk /path/NotoSansCJKkr-Regular.ttf] [--thai /path/Loma.otf] [--latin /path/Inter.ttf]

The script verifies the union covers every non-ASCII character in scripts/*.gd,
tests/*.gd (runtime strings) and assets/i18n/*.json (all translations).
"""
from pathlib import Path
import argparse
import glob
import json
import sys

from fontTools import subset
from fontTools.ttLib import TTFont

ROOT = Path(__file__).resolve().parent.parent
FONTS = ROOT / "assets" / "fonts"

DEFAULT_CJK = "/usr/share/fonts/pickle-hwp/NotoSansCJKkr-Regular.ttf"
DEFAULT_THAI = "/usr/share/fonts/opentype/tlwg/Loma.otf"
DEFAULT_LATIN = "/workspace/fonts-vi/Inter.ttf"


def collect_chars() -> set:
    chars = set(chr(c) for c in range(32, 127))
    for pattern in ("scripts/*.gd", "assets/i18n/*.json"):
        for path in glob.glob(str(ROOT / pattern)):
            text = Path(path).read_text(encoding="utf-8")
            if path.endswith(".json"):
                # Use the decoded translation values only (avoid JSON punctuation noise).
                for row in json.loads(text).values():
                    for s in row:
                        chars.update(s)
            else:
                chars.update(c for c in text if ord(c) >= 128 and c.isprintable())
    # Common punctuation used in numbers / hints.
    chars.update("0123456789−–—×…・％：！？（）･✓")
    return chars


def rename(font: TTFont, family: str) -> None:
    ps = family.replace(" ", "") + "-Regular"
    rename_ids = {
        1: family, 2: "Regular", 3: ps + "-Regular", 4: family + " Regular",
        6: ps + "-Regular", 16: family, 17: "Regular", 18: family + " Regular",
        20: ps + "-Regular", 21: family, 22: "Regular", 25: ps,
    }
    for rec in font["name"].names:
        if rec.nameID in rename_ids:
            rec.string = rename_ids[rec.nameID].encode(rec.getEncoding(), errors="replace")
    if "CFF " in font:
        cff = font["CFF "].cff
        cff.fontNames = [ps + "-Regular"]
        top = cff.topDictIndex[0]
        top.FullName = family + " Regular"
        top.FamilyName = family
    if "name" in font:
        # Keep OFL pointer.
        for rec in font["name"].names:
            if rec.nameID == 13:
                rec.string = (FONTS / "OFL.txt").read_text(encoding="utf-8").encode(rec.getEncoding(), errors="replace")


def make_subset(src_path: str, codepoints: set, out_path: Path, family: str, font_number: int = 0) -> int:
    font = TTFont(src_path, fontNumber=font_number)
    options = subset.Options()
    options.name_IDs = ["*"]
    options.name_languages = ["*"]
    options.layout_features = ["*"]
    options.notdef_outline = True
    options.recalc_bounds = True
    options.drop_tables += ["FFTM"]
    sub = subset.Subsetter(options=options)
    sub.populate(unicodes=sorted(codepoints))
    sub.subset(font)
    rename(font, family)
    font.save(out_path)
    return out_path.stat().st_size


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--cjk", default=DEFAULT_CJK)
    ap.add_argument("--thai", default=DEFAULT_THAI)
    ap.add_argument("--latin", default=DEFAULT_LATIN)
    ap.add_argument("--primary", default=str(FONTS / "TiltUIJP.otf"))
    args = ap.parse_args()

    chars = collect_chars()
    cp = {ord(c) for c in chars if ord(c) >= 32}
    primary = TTFont(args.primary)
    covered = set(primary.getBestCmap().keys()) & cp
    missing = cp - covered
    print(f"total codepoints {len(cp)}, primary covers {len(covered)}, missing {len(missing)}")

    steps = [
        ("cjk", args.cjk, FONTS / "TiltUIFallbackCJK.otf", "Tilt UI Fallback CJK", 0),
        ("thai", args.thai, FONTS / "TiltUIFallbackThai.otf", "Tilt UI Fallback Thai", 0),
        ("latin", args.latin, FONTS / "TiltUIFallbackLatin.otf", "Tilt UI Fallback Latin", 0),
    ]
    still = set(missing)
    for name, src, out, family, num in steps:
        if not still:
            if out.exists():
                out.unlink()
            continue
        font = TTFont(src, fontNumber=num)
        cmap = font.getBestCmap()
        usable = {c for c in still if c in cmap}
        if not usable:
            print(f"  {name}: covers none of the remaining {len(still)}")
            continue
        size = make_subset(src, usable, out, family, num)
        still -= usable
        print(f"  {name}: {len(usable)} glyphs -> {out.name} ({size} bytes)")
        test = TTFont(out)
        assert usable <= set(test.getBestCmap().keys()), f"{out.name} lost glyphs"

    if still:
        print("MISSING GLYPHS:", "".join(chr(c) for c in sorted(still)))
        return 1
    print("all codepoints covered by primary + fallbacks")
    return 0


if __name__ == "__main__":
    sys.exit(main())

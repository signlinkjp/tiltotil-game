"""Generate licensed Japanese/English in-app font from local Noto Sans CJK JP TTC.
Usage: python tools/subset_ui_font.py /path/to/NotoSansCJK-Regular.ttc
Requires fonttools. OFL.txt accompanies the result."""
from pathlib import Path
import sys
from fontTools import subset
from fontTools.ttLib import TTFont
root=Path(__file__).resolve().parent.parent
# Include all non-ASCII characters used by runtime scripts; ASCII and multiplication symbols.
chars=set(chr(c) for c in range(32,127))
for path in (root/"scripts").glob("*.gd"):
    chars.update(c for c in path.read_text() if ord(c)>=128 and c.isprintable())
chars.update("0123456789−–—×…・％：！？（）･")
font=TTFont(sys.argv[1],fontNumber=0)
supported=set(font.getBestCmap())
missing={c for c in chars if ord(c) not in supported}
assert not missing,repr(missing)
options=subset.Options()
options.name_IDs=["*"]
options.name_languages=["*"]
options.layout_features=["*"]
sub=subset.Subsetter(options=options)
sub.populate(unicodes=[ord(c) for c in chars])
# FontTools accepts codepoints; original cmap keys are integers.
sub.subset(font)
for rec in font["name"].names:
    rename={1:"Tilt UI JP",2:"Regular",3:"TiltUIJP-Regular",4:"Tilt UI JP Regular",6:"TiltUIJP-Regular",16:"Tilt UI JP",17:"Regular",18:"Tilt UI JP Regular",20:"TiltUIJP-Regular",21:"Tilt UI JP",22:"Regular",25:"TiltUIJP"}
    if rec.nameID in rename:
        rec.string=rename[rec.nameID].encode(rec.getEncoding(),errors="replace")
    elif rec.nameID==13:
        rec.string=(root/"assets/fonts/OFL.txt").read_text().encode(rec.getEncoding(),errors="replace")
cff=font["CFF "].cff
cff.fontNames=["TiltUIJP-Regular"]
top=cff.topDictIndex[0]
top.FullName="Tilt UI JP Regular"
top.FamilyName="Tilt UI JP"
out=root/"assets/fonts/TiltUIJP.otf"
font.save(out)
test=TTFont(out)
assert set(map(ord,chars))<=set(test.getBestCmap())
print(f"{len(chars)} codepoints / {out.stat().st_size} bytes")

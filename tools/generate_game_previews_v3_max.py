"""Build the home-screen game thumbnails from the project's own v3 MAX quality screenshots.
Sources: docs/previews-v3-max/*.png (fresh Godot renders of the smooth cinematic 3D worlds).
No external artwork. Run with Pillow installed."""
from pathlib import Path
from PIL import Image, ImageOps
root=Path(__file__).resolve().parent.parent
sources={
"log":("20-game-log-landscape.png",0.5,0.46),
"glass":("23-game-glass-portrait.png",0.5,0.52),
"pan":("24-game-pan-portrait.png",0.5,0.47),
"tower":("25-game-tower-portrait.png",0.5,0.45),
"surf":("21-game-surf-landscape.png",0.5,0.55),
"ski":("22-game-ski-portrait.png",0.5,0.50),
"bird":("26-game-bird-landscape.png",0.5,0.55),
"space":("27-game-space-landscape.png",0.5,0.55),
"sky":("28-game-sky-landscape.png",0.5,0.45),
"maze":("29-game-maze-portrait.png",0.5,0.5),
}
out=root/"assets/game_previews";out.mkdir(exist_ok=True)
for key,(name,cx,cy) in sources.items():
    im=Image.open(root/"docs"/"previews-v3-max"/name).convert("RGB")
    if key=="maze":
        im=ImageOps.contain(im,(128,112),Image.Resampling.LANCZOS)
        tile=Image.new("RGB",(128,112),(32,59,62));tile.paste(im,((128-im.width)//2,(112-im.height)//2));im=tile
    else:
        im=ImageOps.fit(im,(128,112),Image.Resampling.LANCZOS,centering=(cx,cy))
    im.save(out/(key+".webp"),"WEBP",quality=84,method=6)
print(sum(p.stat().st_size for p in out.glob("*.webp")),"bytes in 10 source thumbnails")

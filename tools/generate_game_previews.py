"""Build small, local thumbnails from the project's own prior Godot 3D render evidence.
No external artwork. Run from any cwd with Pillow installed."""
from pathlib import Path
from PIL import Image, ImageOps
root=Path(__file__).resolve().parent.parent
sources={
"log":"previews/log.png","glass":"previews/glass.png","pan":"previews/pan.png","tower":"previews/tower.png",
"surf":"previews-No001C/surf.png","ski":"previews-No001C/ski.png",
"bird":"previews-No001D/bird.png","space":"previews-No001D/space-asteroids.png","sky":"previews-No001D/sky.png",
"maze":"previews-No001E/maze-start.png"}
out=root/"assets/game_previews";out.mkdir(exist_ok=True)
for key,relative in sources.items():
    im=Image.open(root/"docs"/relative).convert("RGB")
    if key=="maze":
        # Preserve most of the board; portrait subject is centered in a landscape card.
        im=ImageOps.contain(im,(128,112),Image.Resampling.LANCZOS)
        tile=Image.new("RGB",(128,112),(32,59,62));tile.paste(im,((128-im.width)//2,(112-im.height)//2));im=tile
    else:
        im=ImageOps.fit(im,(128,112),Image.Resampling.LANCZOS,centering=(0.5,0.54))
    im.save(out/(key+".webp"),"WEBP",quality=82,method=6)
print(sum(p.stat().st_size for p in out.glob("*.webp")),"bytes in 10 source thumbnails")

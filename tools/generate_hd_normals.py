"""Create original tangent-space detail maps from the HD procedural texture set.
Run after both texture generators with --hd. No external assets or dependencies
other than numpy and Pillow."""
from pathlib import Path
import numpy as np
from PIL import Image, ImageFilter
out=Path(__file__).resolve().parents[1]/"assets/textures/hd"
strength={"bark":3.1,"endgrain":1.3,"pan_iron":1.1,"pancake":1.6,
          "pancake_toast":1.6,"wood":1.25,"stone":3.3,"cloth":1.4,"alpine_rock":2.8}
for name,scale in strength.items():
    src=Image.open(out/f"{name}.png").convert("L").filter(ImageFilter.GaussianBlur(0.8))
    h=np.asarray(src,dtype=np.float32)/255.0
    dx=(np.roll(h,-1,axis=1)-np.roll(h,1,axis=1))*scale
    dy=(np.roll(h,-1,axis=0)-np.roll(h,1,axis=0))*scale
    v=np.stack([-dx,dy,np.ones_like(h)],axis=2)
    v/=np.linalg.norm(v,axis=2,keepdims=True)
    Image.fromarray(np.uint8(np.clip((v*0.5+0.5)*255,0,255))).save(out/f"{name}_normal.png",optimize=True)

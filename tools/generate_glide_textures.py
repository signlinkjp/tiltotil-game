"""Original procedural texture maps (only required for art regeneration)."""
from pathlib import Path
import sys
import numpy as np
from PIL import Image
out=Path(__file__).resolve().parents[1]/'assets/textures'
hd='--hd' in sys.argv
if hd: out=out/'hd'
out.mkdir(exist_ok=True,parents=True)
rng=np.random.default_rng(1218)
n=512 if hd else 256
y,x=np.mgrid[0:n,0:n]/n
def save(name,arr):
    Image.fromarray(np.clip(arr,0,255).astype('uint8')).save(out/f'{name}.png',optimize=True)
def stripe(name,bg,accent,edge):
    t=np.zeros((n,n,3))+bg
    mask=(np.abs(x-.5)<.12)
    t[mask]=accent
    t[(np.abs(x-.5)>.15)&(np.abs(x-.5)<.176)]=edge
    t[(y<.11)|(y>.91)]=edge
    t+=rng.normal(0,1.7,(n,n,1))
    save(name,t)
stripe('surf_glide',[240,228,192],[29,141,145],[233,119,59])
stripe('ski_glide',[42,62,83],[236,148,57],[220,226,220])
noise=rng.random((n,n))
base=np.asarray(Image.fromarray(rng.random((24,24)).astype('float32')).resize((n,n),Image.Resampling.BICUBIC))
rock=np.array([102,122,139])+((base-.5)*36+(noise-.5)*15)[:,:,None]
save('alpine_rock',rock)

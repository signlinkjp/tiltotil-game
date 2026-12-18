"""Original, deterministic procedural textures. Run with Python + numpy + pillow."""
from pathlib import Path
import sys
import numpy as np
from PIL import Image
out=Path(__file__).resolve().parents[1]/"assets/textures"
hd="--hd" in sys.argv
if hd: out=out/"hd"
out.mkdir(exist_ok=True,parents=True)
rng=np.random.default_rng(1217)
N=512 if hd else 256
y,x=np.mgrid[0:N,0:N]/N
def noise(n):
    a=rng.random((n,n)).astype("float32")
    return np.asarray(Image.fromarray(a).resize((N,N),Image.Resampling.BICUBIC))
n=noise(12); n2=noise(50); fine=rng.random((N,N))
def make(name,base,pattern,amp):
    rgb=np.clip(np.array(base)[None,None,:]+pattern[:,:,None]*np.array(amp)[None,None,:],0,255).astype("uint8")
    Image.fromarray(rgb).save(out/f"{name}.png", optimize=True)
grain=np.sin(2*np.pi*(x*22+1.5*noise(7)+0.5*np.sin(y*9))) *.6 + (n2-.5)*.7
make("bark",[99,63,38],grain,[38,27,19])
r=np.sqrt((x-.5)**2+(y-.5)**2)
rings=np.sin(r*135+3*n)*.55+(n-.5)*.6
make("endgrain",[193,144,88],rings,[44,42,32])
make("pan_iron",[44,51,54],(fine-.5)*.8+(n2-.5)*.4,[18,22,25])
spots=np.minimum(1.0,np.maximum(0,(noise(90)-.58)*2.4))
make("pancake",[225,172,103],(n-.5)*.45-spots*.8+(fine-.5)*.13,[48,48,38])
make("pancake_toast",[185,108,48],(n-.5)*.55-spots*.8+(fine-.5)*.14,[54,49,33])
tiles=np.cos(x*np.pi*28+n*2)*.13+(n-.5)*.7
make("wood",[181,131,85],tiles,[49,44,34])
make("stone",[119,133,129],(n-.5)*.8+(fine-.5)*.2,[55,55,50])
make("cloth",[222,222,222],np.sin(x*2*np.pi*64)*np.sin(y*2*np.pi*64)*.12+(fine-.5)*.1,[48,48,48])

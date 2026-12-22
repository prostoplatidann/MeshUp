from PIL import Image, ImageDraw
import numpy as np
from pathlib import Path
import json
ROOT=Path(__file__).parent
im=Image.open(ROOT/'source.png').convert('RGBA')
names='idle blink crouch anticipation takeoff airborne descent landing recover look point_side point_up thinking happy celebrate goodbye'.split()
# Body anchors manually estimated from original sheet; motion marks excluded.
anchors=[(168,280),(458,280),(765,280),(1072,280),(190,550),(473,525),(765,575),(1073,596),(163,890),(460,887),(756,887),(1070,890),(163,1200),(455,1200),(760,1150),(1070,1200)]
# Actual grid boundaries selected in the gaps between rows/columns.
xs=[0,313,627,940,1254]; ys=[0,303,625,916,1254]
size=384; pivot=(192,310)
frames={}; meta={}
(ROOT/'frames').mkdir(exist_ok=True); (ROOT/'previews').mkdir(exist_ok=True)
for i,name in enumerate(names):
 r,c=divmod(i,4); x,y=xs[c],ys[r]; crop=im.crop((x,y,xs[c+1],ys[r+1])); ax,ay=anchors[i]; dx,dy=pivot[0]-(ax-x),pivot[1]-(ay-y)
 if name=="descent": crop.paste((0,0,0,0),(290,225,crop.width,crop.height))
 if name=="blink": crop.paste((0,0,0,0),(295,200,crop.width,crop.height))
 canvas=Image.new('RGBA',(size,size)); canvas.paste(crop,(dx,dy)); canvas.save(ROOT/'frames'/f'{name}.png',optimize=True); frames[name]=canvas
 meta[name]={'file':f'frames/{name}.png','source_rect':[x,y,xs[c+1],ys[r+1]],'source_anchor':[ax,ay],'pivot':list(pivot)}
seqs={'idle':(['idle','blink','idle'],[1800,120,1000]),'jump':(['idle','crouch','anticipation','takeoff','airborne','descent','landing','recover','idle'],[400,90,90,90,160,120,100,120,400]),'point':(['idle','look','point_side','point_up','idle'],[400,180,850,850,400]),'thinking':(['idle','thinking','idle'],[400,1100,400]),'happy':(['idle','happy','celebrate','happy','idle'],[350,250,180,300,400]),'goodbye':(['idle','goodbye','idle'],[350,900,300])}
for name,(keys,durations) in seqs.items():
 imgs=[]
 for k in keys:
  bg=Image.new('RGBA',(size,size),'#f4eedc'); bg.alpha_composite(frames[k]); imgs.append(bg.convert('RGB'))
 imgs[0].save(ROOT/'previews'/f'{name}.gif',save_all=True,append_images=imgs[1:],duration=durations,loop=0,disposal=2)
json.dump({'canvas':[size,size],'pivot':list(pivot),'frames':meta,'animations':{n:{'frames':k,'duration_ms':d} for n,(k,d) in seqs.items()}},open(ROOT/'manifest.json','w'),indent=2)
contact=Image.new('RGB',(768,820),'#eee9dc'); draw=ImageDraw.Draw(contact)
for i,n in enumerate(names):
 x=i%4*192;y=i//4*205; f=frames[n].resize((192,192));contact.paste(f,(x,y),f);draw.text((x+8,y+190),n,fill='black')
contact.save(ROOT/'contact.png')

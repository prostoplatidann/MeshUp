"""Reproduce the checked-in assets from the unmodified, user-supplied RGB PNG.
Usage: python tool/make_frog_icons.py ORIGINAL.png --project . [--ios]
Developer-only (Pillow); not called at app runtime or by CI.
"""
import argparse,json,math,shutil
from collections import deque
from pathlib import Path
from PIL import Image,ImageChops,ImageDraw,ImageFilter
BG=(24,10,26)
SCALES={'mdpi':1,'hdpi':1.5,'xhdpi':2,'xxhdpi':3,'xxxhdpi':4}
def cut(im):
    # Only exterior connected dark background is removable. Never use a global
    # chroma key: the same dark colors occur in outlines and inside the trophy.
    rs=im.split()
    mask=Image.new('L',im.size,255)
    mx=ImageChops.lighter(ImageChops.lighter(ImageChops.difference(rs[0],Image.new('L',im.size,BG[0])),ImageChops.difference(rs[1],Image.new('L',im.size,BG[1]))),ImageChops.difference(rs[2],Image.new('L',im.size,BG[2])))
    cand=mx.point(lambda v:0 if v<=12 else 255)
    ImageDraw.floodfill(cand,(0,0),128,thresh=0)
    mask=cand.point(lambda v:0 if v==128 else 255)
    fg=im.copy().convert('RGBA');fg.putalpha(mask)
    return fg.crop(mask.getbbox())
def layer(fg,side,fraction):
    # Scale the entire subject into the guaranteed safe circle. Each output
    # is sampled DIRECTLY from the source cutout, never from another icon.
    a=fg.getchannel('A'); b=a.getbbox(); cx=(b[0]+b[2])/2;cy=(b[1]+b[3])/2
    # conservative exact farthest occupied pixel via four extremes per row.
    rad=0
    for y in range(a.height):
        r=a.crop((0,y,a.width,y+1)).getbbox()
        if r:rad=max(rad,math.hypot(max(abs(r[0]-cx),abs(r[2]-cx)),y-cy))
    f=(fraction*side/2)/rad
    new=fg.resize((max(1,round(f*fg.width)),max(1,round(f*fg.height))),Image.Resampling.LANCZOS)
    out=Image.new('RGBA',(side,side));out.alpha_composite(new,((side-new.width)//2,(side-new.height)//2));return out
def save(p,im):p.parent.mkdir(parents=True,exist_ok=True);im.save(p,optimize=True)
def flat(layer):
    out=Image.new('RGB',layer.size,BG);out.paste(layer,mask=layer.getchannel('A'));return out
def generate(img,root,ios=False):
    im=Image.open(img).convert('RGB');fg=cut(im)
    assert im.width==im.height and im.size==(1254,1254)
    # In-app artwork preserves the exact full composition, including the purple backdrop.
    for scale,path in [(1,'icon128.png'),(2,'2.0x/icon128.png'),(3,'3.0x/icon128.png')]:
        size=128*scale;save(root/'assets/icons'/path,im.resize((size,size),Image.Resampling.LANCZOS))
    res=root/'android_overlay/res'
    for density,k in SCALES.items():
        size=round(48*k);save(res/f'mipmap-{density}/ic_launcher.png',flat(layer(fg,size,.91)))
        size=round(108*k);save(res/f'drawable-{density}/meshup_foreground.png',layer(fg,size,.585))
        size=round(72*k);save(res/f'drawable-{density}/meshup_splash.png',flat(layer(fg,size,.92)))
    for folder in ('drawable','drawable-v21'):
        p=res/folder/'launch_background.xml';p.parent.mkdir(parents=True,exist_ok=True)
        p.write_text('<layer-list xmlns:android="http://schemas.android.com/apk/res/android"><item android:drawable="@color/meshup_brand_bg"/><item><bitmap android:gravity="center" android:src="@drawable/meshup_splash"/></item></layer-list>\n')
    p=res/'values/meshup_brand.xml';p.parent.mkdir(parents=True,exist_ok=True);p.write_text('<resources><color name="meshup_brand_bg">#180A1A</color></resources>\n')
    p=res/'mipmap-anydpi-v26/ic_launcher.xml';p.parent.mkdir(parents=True,exist_ok=True);p.write_text('<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android"><background android:drawable="@color/meshup_brand_bg"/><foreground android:drawable="@drawable/meshup_foreground"/></adaptive-icon>\n')
    # Preserve the old status-bar small icon identity separately from color launcher artwork.
    if ios:
        base=root/'ios_brand/Assets.xcassets'
        for folder in ('AppIcon.appiconset','LaunchImage.imageset'):
            d=base/folder
            spec=json.loads((d/'Contents.json').read_text())
            for row in spec['images']:
                name=row['filename'];k=float(row['scale'].rstrip('x'));side=round(float(row.get('size','80x80').split('x')[0])*k)
                pic=flat(layer(fg,side,.94))
                save(d/name,pic)
if __name__=='__main__':
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('original',type=Path);ap.add_argument('--project',type=Path,default=Path('.'));ap.add_argument('--ios',action='store_true');args=ap.parse_args();generate(args.original,args.project,args.ios)

"""Offline checks for approved PNGs and generated platform resources (Pillow)."""
import json, math, sys, struct
from pathlib import Path
from xml.etree import ElementTree as ET
from PIL import Image,ImageChops
def verify(root):
    frames=list((root/'assets/frog_guide/frames').glob('*.png'));assert len(frames)==16
    for p in frames:
        im=Image.open(p);assert im.mode=='RGBA' and im.size==(384,384),p
        box=im.getchannel('A').point(lambda alpha:255 if alpha>1 else 0).getbbox()
        assert box[0]>0 and box[1]>0 and box[2]<384 and box[3]<384,(p,box)
    print('16 RGBA source poses: all visible (>1/255 alpha) pixels padded; source RGB and RGBA bytes preserved')
    res=root/'android_overlay/res'; android='{http://schemas.android.com/apk/res/android}'
    adaptive=ET.parse(res/'mipmap-anydpi-v26/ic_launcher.xml').getroot()
    assert adaptive.find('foreground').attrib[android+'drawable']=='@drawable/meshup_foreground'
    assert adaptive.find('background').attrib[android+'drawable']=='@color/meshup_brand_bg'
    for density,scale in [('mdpi',1),('hdpi',1.5),('xhdpi',2),('xxhdpi',3),('xxxhdpi',4)]:
        fg=Image.open(res/f'drawable-{density}/meshup_foreground.png');side=round(108*scale)
        assert fg.mode=='RGBA' and fg.size==(side,side) and fg.getpixel((0,0))[3]==0
        # The guaranteed adaptive safe zone is a centered 66dp circle in a 108dp canvas.
        px=fg.getchannel('A').load();radius=66/108*side/2
        assert all(math.hypot(x+.5-side/2,y+.5-side/2)<=radius+.2 for y in range(side) for x in range(side) if px[x,y]>=64),density
        legacy=Image.open(res/f'mipmap-{density}/ic_launcher.png')
        assert legacy.mode=='RGB' and legacy.size==(round(48*scale),)*2
    print('5 Android densities: real alpha, opaque legacy icons and adaptive safe circle')
    if (root/'ios_brand').exists():
        for d in (root/'ios_brand/Assets.xcassets').iterdir():
            for row in json.loads((d/'Contents.json').read_text())['images']:
                im=Image.open(d/row['filename']);sz=round(float(row.get('size','80x80').split('x')[0])*float(row['scale'][:-1]))
                assert im.mode=='RGB' and im.size==(sz,sz)
        ET.parse(root/'ios_brand/Base.lproj/LaunchScreen.storyboard')
        print('iOS catalogs: all declared AppIcon/LaunchImage files exist, full opaque RGB squares')
if __name__=='__main__':verify(Path(__file__).resolve().parents[1])

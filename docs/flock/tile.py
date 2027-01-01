# sheets.py <pictures dir> <out dir>: the three flock sheets.
import sys
from PIL import Image, ImageDraw, ImageFont
d,o=[a.rstrip('/')+'/' for a in sys.argv[1:3]]; F='/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf'
def tile(items,out):
    ims=[]
    for n,c,box in items:
        i=Image.open(d+n+'.jpg').convert('RGB'); k=i.width/440
        if box: i=i.crop(tuple(int(v*k) for v in box))
        ims.append((i,c))
    H=max(i.height for i,_ in ims); W=sum(i.width+24 for i,_ in ims)+24
    s=Image.new('RGB',(W,H+90),(220,239,250)); g=ImageDraw.Draw(s); f=ImageFont.truetype(F,22); x=24
    for i,c in ims:
        s.paste(i,(x,66)); g.text((x+i.width/2,33),c,font=f,fill=(20,35,63),anchor='mm'); x+=i.width+24
    s.save(o+out,quality=88); print(o+out,s.size)
T=62
tile([('FLOCK-land-3','Maya comes into reach',None),('FLOCK-land-5','She brakes',None),('FLOCK-landed','She is on your branch',None)],'1-landing.jpg')
tile([('FLOCK-eight','Eight. Sam is asleep, Theo is away',None),('FLOCK-drift-faint','Jon drifts: smaller',None),('FLOCK-dusk',"Dusk. Jon's phone is locked",None)],'2-the-rest.jpg')
# "small phone real" is 709 tall: the simulator's status bar is 42 taller than an SE's.
tile([('FLOCK-width-375','375 wide',(0,T,375,812)),('FLOCK-width-390','390 wide',(0,T,390,844)),('FLOCK-small-phone-real','Smallest phone, 375 x 667',(0,42,375,709)),('FLOCK-largest-text-button','Largest text, smallest phone',(0,T,375,667))],'3-widths.jpg')

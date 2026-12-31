from PIL import Image, ImageDraw, ImageFont
d='/root/scratch/chirp/s3/'; F='/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf'
def tile(items,out,crop=None):
    ims=[]
    for n,c,box in items:
        i=Image.open(d+n+'.jpg').convert('RGB'); k=i.width/440
        if box: i=i.crop(tuple(int(v*k) for v in box))
        ims.append((i,c))
    H=max(i.height for i,_ in ims); W=sum(i.width+24 for i,_ in ims)+24
    s=Image.new('RGB',(W,H+90),(220,239,250)); g=ImageDraw.Draw(s); f=ImageFont.truetype(F,22); x=24
    for i,c in ims:
        s.paste(i,(x,66)); g.text((x+i.width/2,33),c,font=f,fill=(20,35,63),anchor='mm'); x+=i.width+24
    s.save(out,quality=88); print(out,s.size)
o='/root/scratch/chirp/look/'
tile([('FLOCK-land-3','Maya comes into reach',None),('FLOCK-land-5','She brakes',None),('FLOCK-landed','She is on your branch',None)],o+'1-landing.jpg')
tile([('FLOCK-eight','Eight. Sam is asleep, Theo is away',None),('FLOCK-drift-faint','Jon drifts: smaller',None),('FLOCK-dusk',"Dusk. Jon's phone is locked",None)],o+'2-the-rest.jpg')
T=62
tile([('FLOCK-width-375','375 wide',(0,T,375,812)),('FLOCK-width-390','390 wide',(0,T,390,844)),('FLOCK-small-phone','Small phone, 375 x 667',(0,T,375,667)),('FLOCK-largest-text-button','Largest text',(0,T,375,667))],o+'3-widths.jpg')

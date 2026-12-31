# Five pictures at 390: the real simulator screens, untouched, with a caption band above each.
from PIL import Image, ImageDraw, ImageFont
import os
os.chdir(os.path.dirname(os.path.abspath(__file__)))
FONT = '../../assets/fonts/Nunito.ttf'
def font(size, weight):
    f = ImageFont.truetype(FONT, size); f.set_variation_by_axes([weight]); return f
NAVY, W, BAND = (20, 35, 63), 390, 132
SHOTS = [
    ('20', '../find-films/warmer-20-m.jpg', '20 meters', ['The sky is cool.', 'The bird sings slowly.']),
    ('10', '../find-films/warmer-10-m.jpg', '10 meters', ['The sky turns green.', 'The bird is bigger and sings faster.']),
    ('5', '../find-films/warmer-5-m.jpg', '5 meters', ['The sky turns gold.', 'Look up. Your friend is right around here.']),
    ('2', '../find-films/warmer-2-m.jpg', '2 meters', ['The sky is hot.', 'The bird turns and looks at you.']),
    ('0', 'landed-source.jpg', '0 meters', ['Your bird and your friend\'s bird', 'land on the same wire.']),
]
out = []
for i, (n, src, head, lines) in enumerate(SHOTS, 1):
    s = Image.open(src).convert('RGB'); s = s.resize((W, round(W * s.height / s.width)), Image.LANCZOS).crop((0, 0, W, 847))
    p = Image.new('RGB', (W, BAND + 847), NAVY); d = ImageDraw.Draw(p)
    d.text((20, 10), head, font=font(32, 900), fill='white')
    for k, l in enumerate(lines): d.text((20, 54 + 22 * k), l, font=font(17, 700), fill='white')
    d.text((20, 104), 'Simulator picture. Not yet tried on two real phones.', font=font(13, 700), fill=(168, 196, 236))
    p.paste(s, (0, BAND)); p.save(f'{i}-at-{n}-m.png', optimize=True); out.append(p)
s = Image.new('RGB', (5 * W + 4 * 12, BAND + 847), 'white')
for i, p in enumerate(out): s.paste(p, (i * (W + 12), 0))
s.save('all-five.png', optimize=True)

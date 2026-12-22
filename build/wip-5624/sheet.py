import sys, os
from PIL import Image, ImageDraw
D = 'C:/src/zz-island-things/'
# usage: sheet.py out.png w names...   each name n: new D+n.bmp left, old D+old/<n2>.png right (if exists); names may be new=old
out, w = sys.argv[1], int(sys.argv[2])
rows = []
for a in sys.argv[3:]:
    n, _, o = a.partition('=')
    o = o or n
    rows.append((n, o))
h = w * 9 // 16
sheet = Image.new('RGB', (2 * w, (h + 14) * len(rows)), (30, 30, 30))
d = ImageDraw.Draw(sheet)
for i, (n, o) in enumerate(rows):
    y = i * (h + 14)
    d.text((4, y + 1), n + ' (Pegasus, left) / old browser (right)', fill=(255, 255, 255))
    p = D + n + '.bmp'
    if os.path.exists(p):
        sheet.paste(Image.open(p).convert('RGB').resize((w, h)), (0, y + 14))
    q = D + 'old/' + o + '.png'
    if os.path.exists(q):
        sheet.paste(Image.open(q).convert('RGB').resize((w, h)), (w, y + 14))
sheet.save(out)
print(out, sheet.size)

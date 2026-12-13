# W438: side by side of the real strip shots (world signed out, signed-in strip, open account card) and the approved pictures, LIKE FOR LIKE:
# each picture is rendered by C:\src\browser-look\render-scaled.sh at the real shot's own pixel size and UI scale (a 1280x720 shot at 1.25 is a
# 1024x576-point window drawn at device scale 1.25), so the two images are the same size and nothing is resized.
# Usage: w438-compare.py SHOTROOT OUTDIR      SHOTROOT holds s-<scale>-<big 0|1>\circle-*.bmp (the account-circle-test.ps1 -ShotsOnly runs)
import sys, subprocess, os
from PIL import Image
root, out = sys.argv[1], sys.argv[2]
os.makedirs(out, exist_ok=True)
bash = r'C:\Program Files\Git\bin\bash.exe'
pairs = {'world': ('circle-00-world', 'guest'), 'strip': ('circle-0-strip', 'circle'), 'card': ('circle-1-card', 'card')}
for scale in ('1.0', '1.25'):
    for big, size in (('0', '1280x720'), ('1', '1920x1080')):
        for name, (shot, pic) in pairs.items():
            a = Image.open(f'{root}/s-{scale}-{big}/{shot}.bmp').convert('RGB')
            png = f'{out}/picture-{name}-{size}-scale{scale}.png'
            subprocess.run([bash, '/c/src/browser-look/render-scaled.sh', pic, png.replace('\\', '/').replace('C:', '/c'), str(a.width), str(a.height), scale, 'w438'], check=True)
            b = Image.open(png).convert('RGB')
            if b.size != a.size:
                print('SIZE DIFFERS', name, size, scale, a.size, b.size)
                b = b.resize(a.size)
            c = Image.new('RGB', (a.width * 2 + 8, a.height), (255, 0, 255))
            c.paste(a, (0, 0)); c.paste(b, (a.width + 8, 0))
            c.save(f'{out}/compare-{name}-{size}-scale{scale}.png')
            print(name, size, scale, a.size, 'ok')

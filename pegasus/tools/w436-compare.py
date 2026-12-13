# W436: side by side of the real strip shots (world signed out, signed-in strip, open account card) and the approved pictures.
# Usage: w436-compare.py SHOTROOT OUTDIR      SHOTROOT holds s-<scale>-<big 0|1>\circle-*.bmp (the account-circle-test.ps1 -ShotsOnly runs)
import sys
from PIL import Image
root, out = sys.argv[1], sys.argv[2]
look = r'C:\Users\jondg\MyDrive\Incubator\3D Web\Sessions\look-2026-12-12'
pairs = {'world': ('circle-00-world', 'guest'), 'strip': ('circle-0-strip', 'circle'), 'card': ('circle-1-card', 'card')}
for scale in ('1.0', '1.25'):
    for big, size in (('0', '1280x720'), ('1', '1920x1080')):
        for name, (shot, pic) in pairs.items():
            a = Image.open(f'{root}/s-{scale}-{big}/{shot}.bmp').convert('RGB')
            b = Image.open(f'{look}/{pic}-{size}.png').convert('RGB').resize(a.size)
            c = Image.new('RGB', (a.width * 2 + 8, a.height), (255, 0, 255))
            c.paste(a, (0, 0)); c.paste(b, (a.width + 8, 0))
            c.save(f'{out}/compare-{name}-{size}-scale{scale}.png')
            print(name, size, scale, a.size, 'ok')

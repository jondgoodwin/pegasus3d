# W429: side-by-side of the lane's shots and the look pictures. Usage: w429-compare.py SHOTDIR OUTDIR   (1280x720 shots at scale 1.25)
import sys
from PIL import Image
shots, out = sys.argv[1], sys.argv[2]
look = r'C:\Users\jondg\MyDrive\Incubator\3D Web\Sessions\look-2026-12-11'
pairs = {'menu': ('menu-open', 'menu'), 'portal': ('menu-portal', 'portal'), 'hint': ('hint-world', 'world'), 'https-strip': ('https-strip', 'signedin')}
for name, (shot, pic) in pairs.items():
    a = Image.open(f'{shots}/{shot}.bmp').convert('RGB')
    a.save(f'{out}/w429-{name}-1280x720.png')
    b = Image.open(f'{look}/{pic}-1280x720.png').convert('RGB').resize(a.size)
    c = Image.new('RGB', (a.width * 2 + 8, a.height), (255, 0, 255))
    c.paste(a, (0, 0)); c.paste(b, (a.width + 8, 0))
    c.save(f'{out}/w429-compare-{name}-1280x720.png')
    print(name, 'ok')

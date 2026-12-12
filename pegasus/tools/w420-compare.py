# W420: side-by-side pictures of the lane's shots and the approved look pictures. Usage: w420-compare.py SHOTDIR SIZE OUTDIR   (SIZE 1280x720 or 1920x1080)
import sys
from PIL import Image
shots, size, out = sys.argv[1], sys.argv[2], sys.argv[3]
look = r'C:\Users\jondg\MyDrive\Incubator\3D Web\Sessions\look-2026-12-11'
pairs = {'register': 'register-1-filled', 'code': 'register-2-code', 'signin': 'signin-0-email', 'waiting': 'waiting-0-sheet', 'signedin': 'register-4-toast'}
for name, shot in pairs.items():
    a = Image.open(f'{shots}/{shot}.bmp').convert('RGB')
    b = Image.open(f'{look}/{name}-{size}.png').convert('RGB').resize(a.size)
    a.save(f'{out}/w420-{name}-{size}.png')
    c = Image.new('RGB', (a.width * 2 + 8, a.height), (255, 0, 255))
    c.paste(a, (0, 0)); c.paste(b, (a.width + 8, 0))
    c.save(f'{out}/w420-compare-{name}-{size}.png')
    print(name, size, 'ok')

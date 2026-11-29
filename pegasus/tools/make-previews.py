"""Preview pictures for portal cards (W198): a --shot at each world's arrival, shrunk to 240x135 and saved as NAME.preview.png beside
the world (the host world ships them; a card never fetches its picture from the destination).
  python make-previews.py WORLDS_DIR [NAME ...]        names default to cardshub and cardsb
  --pegasus EXE                                         the browser (default ..\\build\\release\\pegasus.exe)
Needs Pillow (a tool, not part of the browser)."""
import os, subprocess, sys, tempfile
from PIL import Image

here = os.path.dirname(os.path.abspath(__file__))
args = sys.argv[1:]
exe = os.path.join(here, '..', 'build', 'release', 'pegasus.exe')
if '--pegasus' in args:
    i = args.index('--pegasus'); exe = args[i + 1]; del args[i:i + 2]
worlds = args[0]
names = args[1:] or ['cardshub', 'cardsb']
env = dict(os.environ)
env['PATH'] += r';C:\libs\SDL3-3.4.16\lib\x64'
for n in names:
    bmp = os.path.join(tempfile.gettempdir(), n + '-preview.bmp')
    if os.path.exists(bmp): os.remove(bmp)
    subprocess.run([exe, '--no-audio', '--world', os.path.join(worlds, n + '.ddd'), '--shot', bmp], env=env, check=True, capture_output=True)
    img = Image.open(bmp).convert('RGB').resize((240, 135), Image.LANCZOS)
    out = os.path.join(worlds, n + '.preview.png')
    img.save(out)
    print(out, os.path.getsize(out), 'bytes')

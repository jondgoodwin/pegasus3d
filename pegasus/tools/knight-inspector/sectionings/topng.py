import sys, os
from PIL import Image
im = Image.open(sys.argv[1]).convert('RGB')
w, h = im.size
if w > 1280:
    im = im.resize((1280, int(h * 1280 / w)))
im.save(sys.argv[2])
os.remove(sys.argv[1])

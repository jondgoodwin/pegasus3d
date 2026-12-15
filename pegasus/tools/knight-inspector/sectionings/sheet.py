from PIL import Image
import sys
d='C:/src/knight-inspector/shots/sectionings/'
for v in ['6-face-join-wire','1-final-surface']:
    for l in ['surface','surface-wire','pieces','sections']:
        ims=[Image.open(f'{d}{L}-{v}-{l}.png').convert('RGB') for L in 'ABC']
        w,h=ims[0].size; s=800/w
        ims=[i.resize((800,int(h*s))) for i in ims]
        H=ims[0].size[1]
        out=Image.new('RGB',(2400,H))
        for k,i in enumerate(ims): out.paste(i,(800*k,0))
        out.save(f'C:/src/zz-w273/sheets/{v}-{l}.jpg',quality=85)
print(w,h)

# usage: mksections.py OUTFILE DIR name[:m] ...   (:m = also mirror in x). Ring edges = face edges between consecutive vertex indices.
import sys,struct
sys.path.insert(0,'C:/src/zz-w273')
from peek import load
def bits(x): return struct.unpack('<I',struct.pack('<f',x))[0]
out=sys.argv[1]; d=sys.argv[2]; lines=[]
for g,spec in enumerate(sys.argv[3:]):
    nm,_,m=spec.partition(':')
    V,F,_=load(d+'s_%s.poly'%nm)
    E=set()
    for f in F:
        vs=f[1:]
        for i in range(len(vs)):
            a,b=vs[i],vs[(i+1)%len(vs)]
            if abs(a-b)==1: E.add(min(a,b))
    runs=[];cur=None
    for a in sorted(E):
        if cur and cur[-1]==a: cur.append(a+1)
        else:
            if cur: runs.append(cur)
            cur=[a,a+1]
    if cur: runs.append(cur)
    polys=[]
    for r in runs:
        polys.append([V[i] for i in r])
        if m: polys.append([(-V[i][0],V[i][1],V[i][2]) for i in r])
    s='s %d %d\n'%(g,len(polys))
    for p in polys:
        s+='%d '%len(p)+' '.join('%d %d %d'%(bits(x),bits(y),bits(z)) for x,y,z in p)+'\n'
    lines.append(s)
    print(nm,len(runs),'runs',len(polys),'polylines')
open(out,'w').write(''.join(lines))

import sys, os, math
def load(n):
    p=f'C:/src/knight-inspector/polys/s_{n}.poly'
    if not os.path.exists(p): return None
    pts=[]; nf=0
    for l in open(p):
        if l[0]=='v': pts.append(tuple(map(float,l.split()[1:4])))
        elif l[0]=='f': nf+=1
    return pts,nf
st=open('C:/src/knight-inspector/stages.txt').read().split()[1:]
prev=None
for s in st:
    d=load(s)
    if not d: continue
    pts,nf=d
    line=f'{s:10s} v={len(pts):6d} f={nf:6d}'
    if prev:
        a=prev[1]; m=min(len(a),len(pts))
        ds=sorted(math.dist(a[i],pts[i]) for i in range(m))
        same=sum(1 for x in ds if x<1e-4)
        line+=f'  prefix-vs-{prev[0]}: n={m} identical={same/m:.3f} median={ds[m//2]:.4f} p90={ds[int(m*.9)]:.4f} max={ds[-1]:.3f}'
    print(line)
    prev=(s,pts)

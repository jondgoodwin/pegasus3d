import math,sys
sys.path.insert(0,'C:/src/knight-inspector/tools')
exec(open('C:/src/knight-inspector/tools/prov.py').read().split("st=open")[0])
fin=load('final')[0]; N=len(fin)
def cmp(name,off,pts):
    m=len(pts); ds=sorted(math.dist(fin[off+i],pts[i]) for i in range(m))
    print(f'{name:8s} offset {off:6d} n={m:6d} identical={sum(1 for x in ds if x<1e-4)/m:.4f} median={ds[m//2]:.5f} max={ds[-1]:.4f}')
sizes=[(n,len(load(n)[0])) for n in ['eyeR','eyeL','earR','earL','maneCut','turned']]
w=N-sum(s for _,s in sizes); print('whole size',w)
cmp('browed',0,load('browed')[0])
off=w
for n,s in sizes: cmp(n,off,load(n)[0]); off+=s

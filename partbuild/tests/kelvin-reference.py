import math
def g(x,mu,s1,s2):
    t=(x-mu)/(s1 if x<mu else s2); return math.exp(-0.5*t*t)
def cmf(l):  # Wyman, Sloan, Shirley 2013, multi-lobe fit of CIE 1931 (nm)
    x=1.056*g(l,599.8,37.9,31.0)+0.362*g(l,442.0,16.0,26.7)-0.065*g(l,501.1,20.4,26.2)
    y=0.821*g(l,568.8,46.9,40.5)+0.286*g(l,530.9,16.3,31.1)
    z=1.217*g(l,437.0,11.8,36.0)+0.681*g(l,459.0,26.0,13.8)
    return x,y,z
def lin(c): return c
def planck(l,T):
    lm=l*1e-9; c2=1.4388e-2
    return 1/(lm**5*(math.exp(c2/(lm*T))-1))
def ref(T):
    X=Y=Z=0
    for l in range(360,831):
        x,y,z=cmf(l); p=planck(l,T); X+=x*p;Y+=y*p;Z+=z*p
    r= 3.2406*X-1.5372*Y-0.4986*Z
    gg=-0.9689*X+1.8758*Y+0.0415*Z
    b= 0.0557*X-0.2040*Y+1.0570*Z
    r,gg,b=[max(v,0) for v in (r,gg,b)]
    m=max(r,gg,b); return (r/m,gg/m,b/m)
def s2l(c):
    c/=255
    return c/12.92 if c<=0.04045 else ((c+0.055)/1.055)**2.4
def helland(K):
    t=K/100
    r=255 if t<=66 else 329.698727446*(t-60)**-0.1332047592
    if t<=66: gg=99.4708025861*math.log(t)-161.1195681661 if t>1 else 0
    else: gg=288.1221695283*(t-60)**-0.0755148492
    if t>=66: b=255
    elif t<=19: b=0
    else: b=138.5177312231*math.log(t-10)-305.0447927307
    cl=lambda v:min(255,max(0,v))
    r,gg,b=[s2l(cl(v)) for v in (r,gg,b)]
    m=max(r,gg,b); return (r/m,gg/m,b/m)
import sys
worst=0
for K in range(1000,12001,250):
    a=ref(K);h=helland(K);e=max(abs(a[i]-h[i]) for i in range(3)); worst=max(worst,e)
    if K in (1000,1900,2700,4000,6500,10000,12000) or e>0.05: print(K,[round(v,4) for v in a],[round(v,4) for v in h],round(e,4))
print("worst",worst)
print("--- test points")
for K in (1900,2700,4000,6500,10000):
    a=ref(K);h=helland(K);print(K,[round(v,4) for v in a],[round(v,4) for v in h],round(max(abs(a[i]-h[i]) for i in range(3)),4))

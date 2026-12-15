import sys
for p in sys.argv[1:]:
    t=0;q=0
    for l in open(p):
        if l.startswith('f '):
            n=int(l.split()[1]); t+=n-2; q+= (n==4)
    print(p,t,q)

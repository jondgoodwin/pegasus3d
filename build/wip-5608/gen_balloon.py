import math
f=1.04
P=[(0.24,0),(0.95*f,0.62),(1.5*f,2.3),(0,2.2)]
pts=[]
for i in range(25):
    t=i/24;u=1-t
    x=sum(c*p[0] for c,p in zip((u**3,3*u*u*t,3*u*t*t,t**3),P))
    y=sum(c*p[1] for c,p in zip((u**3,3*u*u*t,3*u*t*t,t**3),P))
    pts.append('(%.3f, %.3f)'%(x*9,y*9))
env=', '.join(pts)
cab=[]
for q in range(4):
    th=math.pi/4+q*math.pi/2
    for k in range(-2,4):
        a=th+2*math.pi*k/24
        fx,fz=1.8*math.cos(a),-1.8*math.sin(a)
        cx,cz=0.55*1.4142136*math.cos(th),-0.55*1.4142136*math.sin(th)
        cab.append('bar(%.3f, -1.35, %.3f, %.3f, -2.71, %.3f, 0.0144)'%(fx,fz,cx,cz))
cables=',\n          '.join(cab)
RING=lambda y0,y1:'lathe(profile: [(0.29, %.2f), (0.35, %.2f), (0.35, %.2f), (0.29, %.2f)], steps: 16)'%(y0,y0,y1,y1)
coil=', '.join(RING(-2.67+0.07*i,-2.61+0.07*i) for i in range(5))
BALLOON='''
    part balloon, inWorld: false {                       // after balloon.cone: 20 m tall (9 m a unit), the mouth at the part's origin, the basket 5.58 m below it
      // One gore: the old envelope's cubic Bezier (0.24,0) (0.988,0.62) (1.56,2.3) (0,2.2) sampled in 24 steps, lathed over 15 degrees
      fn gore(k: number) shape {
        turn(lathe(profile: [@ENV@], angle: 0.261799, steps: 3), by: k * 0.261799)
      }
      // Gores 3k, 3k+1, 3k+2 in the three main colours of the chevrons (yellow, teal, blue): eight of each round the axis
      part goresYellow: arrayRadial(gore(0), count: 8), material: materials.balloonYellow;
      part goresTeal: arrayRadial(gore(1), count: 8), material: materials.balloonTeal;
      part goresBlue: arrayRadial(gore(2), count: 8), material: materials.balloonBlue;
      part skirt: lathe(profile: [(1.8, -1.35), (2.025, -0.63), (2.16, 0)], steps: 48), material: materials.balloonRed;
      fn bar(ax: number, ay: number, az: number, bx: number, by: number, bz: number, r: number) shape {
        let o = outline.rectangle(width: 2 * r, height: 2 * r);
        loftAlong(profiles: [o, o], spine: spine.line(from: (ax, ay, az), to: (bx, by, bz)))
      }
      fn bx(x0: number, y0: number, z0: number, x1: number, y1: number, z1: number) shape {
        move(box(width: x1 - x0, height: y1 - y0, depth: z1 - z0), by: ((x0 + x1) / 2, y0, (z0 + z1) / 2))
      }
      // The burner frame: the ring, four uprights from the basket's rim corners, four spokes, the can, the launch button's mount
      part frame: join([bar(0.55, -2.71, 0.55, 0.55, -2.71, -0.55, 0.03), bar(0.55, -2.71, -0.55, -0.55, -2.71, -0.55, 0.03),
                        bar(-0.55, -2.71, -0.55, -0.55, -2.71, 0.55, 0.03), bar(-0.55, -2.71, 0.55, 0.55, -2.71, 0.55, 0.03),
                        bar(0.97, -4.30, 0.97, 0.55, -2.71, 0.55, 0.035), bar(0.97, -4.30, -0.97, 0.55, -2.71, -0.55, 0.035),
                        bar(-0.97, -4.30, -0.97, -0.55, -2.71, -0.55, 0.035), bar(-0.97, -4.30, 0.97, -0.55, -2.71, 0.55, 0.035),
                        bar(0.24, -2.71, 0, 0.55, -2.71, 0, 0.03), bar(-0.24, -2.71, 0, -0.55, -2.71, 0, 0.03),
                        bar(0, -2.71, 0.24, 0, -2.71, 0.55, 0.03), bar(0, -2.71, -0.24, 0, -2.71, -0.55, 0.03),
                        lathe(profile: [(0, -2.80), (0.26, -2.80), (0.26, -2.29), (0.2, -2.21), (0.17, -2.16), (0, -2.16)], steps: 24),
                        bx(-0.62, -4.42, -0.95, -0.42, -4.24, -0.83)]), material: materials.charcoal;
      // The coil: the old tube wound five times round the can; here five stacked rings (a helix is not a call yet)
      part coil: join([@COIL@]), material: materials.copper;
      part valves: join([move(lathe(profile: [(0, -0.07), (0.05, -0.07), (0.05, 0.07), (0, 0.07)], steps: 12), by: (0.42, -2.71, 0)),
                         move(lathe(profile: [(0, -0.07), (0.05, -0.07), (0.05, 0.07), (0, 0.07)], steps: 12), by: (-0.42, -2.71, 0)),
                         bx(0.40, -2.64, -0.1, 0.44, -2.61, 0.1), bx(-0.44, -2.64, -0.1, -0.40, -2.61, 0.1),
                         lathe(profile: [(0.165, -2.22), (0.215, -2.22), (0.215, -2.17), (0.165, -2.17)], steps: 24)]), material: materials.brass;
      // The 24 load cables, six to each corner of the frame, from the foot of a gore's seam
      part cables: join([@CABLES@]), material: materials.cable;
      // The basket: floor, two side walls and the back wall, open at the front (+z), 1.9 m square inside; leather rolls on the wall tops
      part basket: join([bx(-1.02, -5.58, -1.02, 1.02, -5.46, 1.02), bx(-1.02, -5.58, -1.02, -0.95, -4.36, 1.02),
                         bx(0.95, -5.58, -1.02, 1.02, -4.36, 1.02), bx(-0.95, -5.58, -1.02, 0.95, -4.36, -0.95)]), material: materials.wicker;
      part rim: join([bx(-1.035, -4.36, -1.035, -0.935, -4.30, 1.035), bx(0.935, -4.36, -1.035, 1.035, -4.30, 1.035),
                      bx(-0.935, -4.36, -1.035, 0.935, -4.30, -0.935), bx(-1.035, -5.58, 1.02, 1.035, -5.46, 1.035)]), material: materials.leather;
      part launchCap: lathe(profile: [(0, -4.24), (0.07, -4.24), (0.07, -4.205), (0, -4.205)], steps: 24), material: materials.capRed, at: (-0.52, 0, -0.89);
    }
'''.replace('@ENV@',env).replace('@COIL@',coil).replace('@CABLES@',cables)
print(BALLOON)

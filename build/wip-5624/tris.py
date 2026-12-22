import sys, os, struct, glob, re
# usage: tris.py costdir  -> per object: mesh entries, triangles (index count / 3), vertices
d = sys.argv[1]
for cd in sorted(glob.glob(os.path.join(d, 'cache-*'))):
    name = os.path.basename(cd)[6:]
    tri = vert = n = 0
    for fn in glob.glob(os.path.join(cd, '*')):
        b = open(fn, 'rb').read()
        if len(b) < 90:
            continue
        kind = struct.unpack_from('<I', b, 8)[0]
        p = 48 + 36
        try:
            nv = struct.unpack_from('<I', b, p)[0]; p += 4 + nv * 12
            nn = struct.unpack_from('<I', b, p)[0]; p += 4 + nn * 12
            nu = struct.unpack_from('<I', b, p)[0]; p += 4 + nu * 8
            ni = struct.unpack_from('<I', b, p)[0]
        except Exception:
            continue
        if nn != nv or p + 4 + ni * 4 > len(b):
            continue   # a material entry
        tri += ni // 3; vert += nv; n += 1
    t = ''
    lg = os.path.join(d, name + '.log')
    if os.path.exists(lg):
        for l in open(lg, errors='replace'):
            m = re.search(r'all (\d+) keys landed (\d+) ms', l)
            if m:
                t = 'keys %s landed %s ms' % (m.group(1), m.group(2))
    print('%-14s meshes %3d triangles %7d vertices %7d  %s' % (name, n, tri, vert, t))

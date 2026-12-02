tab = {
 'body': (0, 8322), 'face': (8322, 29216), 'sheetsTrim': (37538, 17816),
 'facetR': (55354, 3995), 'facetL': (59349, 3885), 'brow': (63234, 455), 'nostrils': (63689, 20628),
 'eyeR': (84317, 362), 'eyeL': (84679, 362), 'earR': (85041, 3282), 'earL': (88323, 3282),
 'maneCut': (91605, 2535), 'turned': (94140, 1826),
}
out = []
for l in open('C:/src/knight-inspector/bundle/origins.txt'):
    p = l.split()
    if len(p) < 5:
        continue
    s, c = tab[p[4]]
    out.append(f'{p[0]} {s} {c} {p[3]} {p[4]}')
open('C:/src/zz-w273/bundleC/origins.txt', 'w').write('\n'.join(out) + '\n')

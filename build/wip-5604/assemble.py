import sys, os
d = 'C:/src/zz-lanes/5604/'
names = sys.argv[1:]   # design part files, in order, e.g. balloon bridge
head = open(d + 'head.txt').read()
tail = open(d + 'tail.txt').read()
mats = ''
body = ''
places = ''
for n in names:
    body += open(d + 'p_' + n + '.txt').read()
    if os.path.exists(d + 'm_' + n + '.txt'):
        mats += open(d + 'm_' + n + '.txt').read()
    if os.path.exists(d + 'pl_' + n + '.txt'):
        places += open(d + 'pl_' + n + '.txt').read()
sys.stdout.write(head.replace('@MATS@\n', mats) + body + tail.replace('@PLACES@\n', places))

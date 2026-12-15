# W296: one shortened script line per stage, for the inspector's script panel.
# usage: python -I mkscript.py stages.ddd stages.txt out.txt
# Each stage is `fn stage_NAME() shape { ... let NAME = call(...); ... }`; the line is that `let` statement,
# long number lists elided to a dots character, long lists of calls elided.
import re, sys

src = open(sys.argv[1], encoding='utf8').read().split('\n')
names = [l.strip() for l in open(sys.argv[2]) if l.strip()]
starts = {}
for i, l in enumerate(src):
    m = re.match(r'\s*fn stage_(\w+)\(', l)
    if m:
        starts[m.group(1)] = i

DOTS = '…'


def elide_numbers(s):
    prev = None
    s = s.replace('[]', DOTS)
    while prev != s:
        prev = s
        s = re.sub(r'[\(\[]\s*[-+0-9.eE, ' + DOTS + r']*[0-9' + DOTS + r'][-+0-9.eE, ' + DOTS + r']*[\)\]]', DOTS, s)
        s = re.sub(r'[\(\[]\s*' + DOTS + r'(\s*,\s*' + DOTS + r')*\s*[\)\]]', DOTS, s)
    return s


def elide_big_groups(s, limit=34):
    out = []
    i = 0
    while i < len(s):
        if s[i] == '[':
            d = 0
            j = i
            while j < len(s):
                if s[j] == '[':
                    d += 1
                elif s[j] == ']':
                    d -= 1
                    if d == 0:
                        break
                j += 1
            inner = s[i:j + 1]
            out.append(DOTS if len(inner) > limit else inner)
            i = j + 1
        else:
            out.append(s[i])
            i += 1
    return ''.join(out)


def short(stmt, maxlen=110):
    s = re.sub(r'\s+', ' ', stmt).strip()
    s = re.sub(r'^let ', '', s).rstrip(';')
    s = elide_numbers(s)
    s = elide_big_groups(s)
    s = re.sub(r'\(\s*' + DOTS + r'(\s*,\s*' + DOTS + r')+\s*\)', '(' + DOTS + ')', s)
    s = re.sub(r'(\d+\.\d{4})\d+', r'\1', s)
    if len(s) > maxlen:
        s = s[:maxlen - 1].rstrip(',( ') + ' ' + DOTS
    return s


res = []
miss = []
for n in names:
    if n not in starts:
        res.append(n + ' (script not found)')
        miss.append(n)
        continue
    i = starts[n]
    ind = len(src[i]) - len(src[i].lstrip())
    j = i + 1
    while not (src[j].strip() == '}' and len(src[j]) - len(src[j].lstrip()) == ind):
        j += 1
    body = src[i + 1:j]
    k = None
    for b, l in enumerate(body):
        if re.match(r'\s*let ' + n + r'\b\s*=', l):
            k = b
    if k is None:
        # the stage is its last expression (final): show it as `name = expression`
        last = [l for l in body if l.strip() and not l.strip().startswith('//')][-1]
        res.append(short(n + ' = ' + last.strip()))
        miss.append(n)
        continue
    own = len(body[k]) - len(body[k].lstrip())
    st = [body[k]]
    b = k + 1
    while b < len(body) and (not body[b].strip() or len(body[b]) - len(body[b].lstrip()) > own):
        st.append(body[b])
        b += 1
    res.append(short(' '.join(st)))
open(sys.argv[3], 'w', encoding='utf8').write('\n'.join(res) + '\n')
print('no let found for:', miss)

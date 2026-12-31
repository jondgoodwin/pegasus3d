#!/usr/bin/env python3
"""W514: convert a world from the old written form (indented lines) to the form of Guide 1 (braces and semicolons, kind words).

usage: convert-world.py FILE.ddd ...          rewrite each file in place; print what was left unconverted, one line each
       convert-world.py --stdout FILE.ddd     print the converted text instead
       convert-world.py --all                 every .ddd world of the repository (git ls-files), in place
       convert-world.py --folder DIR          every .ddd under DIR, tracked by git or not, leaving out .git, in place
       convert-world.py --check FILE.ddd ...  change nothing; exit 1 if a file would change
       --waypoints with any of these          run rule 11 alone: nothing else in a file changes
       --guide2 with any of these             also run the Guide 2 rules (RULES_GUIDE2), which no world has had yet

The language's written form keeps changing while Jon goes through it. A change to the form is made HERE (a new rule, or an
edit to one), then this is run over every world: worlds are never edited by hand for it. The rule is the manual's page for the form;
each is one function below, called in the order of RULES: 5 solid(self, derived) goes; 4 box(x: a ..= b ...) becomes
box(width, height, depth) with the bottom centre in `at:` (expressions, rotation and portal-card boxes included; a box it cannot
convert exactly stays old, with a note); 0 `solid: false`; 3 plain( -> matte(; 2 kind words; 1 braces and semicolons; 6 a bare
`material: if ... { } else { }` (brackets from an earlier run come off). One way to say "where" (21 Dec): 7 `area(self, SHAPE)`
becomes a `zone NAME: SHAPE, at: p;` line; 8 a shape's own `at:` becomes `move(shape, by: p)`; 9 every range box left (nested in
join/union/let/var/move/turn, or a part's own that rule 4 could not put in `at:`) becomes `move(box(width, height, depth), by: centre)`;
only a mistake world's deliberate mistake (backward range, a unit bound, an unclosed fixture) keeps the old `box(x: ..)`. 10 `union(a, b)`
and `difference(a, b)` take one list of shapes: `union([a, b])`, `union([a, b], crease: 1)`. Run again over a converted file and nothing changes
(every rule leaves alone what is already in the new form; tested over every tracked .ddd by convert-world-test.py).
11 (W716) `arrival NAME` becomes `waypoint NAME`, the label `arrival:` of a `portal(...)` becomes `waypoint:`, and
`folder arrivals { ... }` goes, its lines (`import` lines among them, in order) standing where it stood. A file where a
waypoint's or such an import's name would equal the name of something else directly in the world, or whose folder holds
anything but waypoints and imports, is left alone and listed.

How it works: a file is read as the old lexer reads it (a thing is a logical line: its physical lines, joined while a bracket is
open or a line ends in ','; things nest by indentation) into Things whose text is kept as tokens, so what a rule does not touch
comes out byte for byte. The rules edit the tokens; the last step writes the file, with the closing '}' of each thing that holds
others on a line of its own, indented as the thing was. A rule that cannot convert a thing leaves it as it was and says so in
`doc.notes`.
"""
import re
import subprocess
import sys
from fractions import Fraction
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent.parent
LIGHT_FALLBACK = {'sunLight', 'pointLight', 'spotLight'}
MATERIAL_FALLBACK = {'physical', 'pbr', 'plain', 'matte', 'water', 'reflective', 'translucent', 'clearCoat', 'glowing'}
NOT_SOLID_MATERIALS = ('glow', 'water', 'pondWater', 'sea', 'sky')      # rule 0: the materials of what is not solid
NOT_SOLID_SHAPES = ('islandSea', 'water')                                # rule 0: and the shapes of it
KIND_WORDS = {'world', 'part', 'folder', 'material', 'light', 'arrival', 'waypoint', 'player'}   # the words a thing that holds others may begin with
FRAME_SETTINGS = {'rotation', 'scale', 'facing', 'turn', 'size'}         # rule 4: settings that turn or scale a part's own frame


# ---- the text as tokens

TOKEN = re.compile(r'''(?P<comment>//[^\n]*)|(?P<str>"[^"\n]*")|(?P<nl>\n)|(?P<ws>[ \t\r]+)|(?P<num>\d+(?:\.\d+)?)
    |(?P<name>[A-Za-z_]\w*)|(?P<op>\.\.=|\.\.<|==|!=|<=|>=|&&|\|\||.)''', re.X)


class Tok:
    __slots__ = ('kind', 'text')

    def __init__(self, kind, text):
        self.kind = kind
        self.text = text

    def __repr__(self):
        return '%s:%r' % (self.kind, self.text)


def tokenize(text):
    return [Tok(m.lastgroup, m.group()) for m in TOKEN.finditer(text)]


def text_of(toks):
    return ''.join(t.text for t in toks)


def is_blank(t):
    return t.kind in ('ws', 'nl', 'comment')


def code_of(line):
    """A physical line without its comment (a '//' inside a text is not one)."""
    quoted = False
    for i, c in enumerate(line):
        if c == '"':
            quoted = not quoted
        elif not quoted and c == '/' and line[i + 1:i + 2] == '/':
            return line[:i]
    return line


def bracket_delta(code):
    """How many more brackets the code opens than it closes (a text in quotes holds none)."""
    n = 0
    for c in re.sub(r'"[^"]*"', '""', code):
        if c in '([{':
            n += 1
        elif c in ')]}':
            n -= 1
    return n


# ---- things: the logical lines of a file

class Thing:
    def __init__(self, lead, indent, lines, number):
        self.lead = lead                  # the blank and comment-only lines before it, as written
        self.indent = indent
        self.number = number              # the line it begins on, from 1
        self.toks = tokenize('\n'.join(lines))
        self.parent = None
        self.children = []
        self.term = None                  # the token of a ';' or block-opening '{' the thing already ends with (new form), else None
        self.word = self.first_word()     # what it begins with: 'part', 'fn', 'each', 'on', '}' ...
        self.term = self.find_term()
        self.ending = ''                  # what rule 1 puts at its end: '{', ';' or nothing
        self.deleted = False

    def first_word(self):
        sig = self.sig()
        if not sig:
            return ''
        t = self.toks[sig[0]]
        return t.text

    def sig(self):
        """The indices of the tokens that are not spaces, line ends or comments, and not the ';' or '{' the thing already ends with."""
        return [i for i, t in enumerate(self.toks) if not is_blank(t) and t is not self.term]

    def find_term(self):
        """A thing already in the new form ends with ';' (it holds nothing) or, for a kind word, '{' (it holds others): that token
        belongs to the form, not to the thing's code, so the rules leave it where it is and write no second one."""
        sig = [i for i, t in enumerate(self.toks) if not is_blank(t)]
        if len(sig) < 2:
            return None
        last = self.toks[sig[-1]].text
        if (last == ';' and self.word not in ('each', 'fn', '}')) or (last == '{' and self.word in KIND_WORDS):
            return self.toks[sig[-1]]
        return None

    def code(self):
        return text_of(self.toks[i] for i in self.sig())

    def set_word(self, word):
        self.toks[self.sig()[0]] = Tok('name', word)
        self.word = word

    def items(self):
        """The thing split at its commas outside brackets: a list of (first, last) token indices of each item. Not for a fn."""
        sig = self.sig()
        out = []
        depth = 0
        start = None
        for i in sig:
            t = self.toks[i]
            if t.kind == 'op' and t.text in '([{':
                depth += 1
            elif t.kind == 'op' and t.text in ')]}':
                depth -= 1
            if depth == 0 and t.kind == 'op' and t.text == ',':
                if start is not None:
                    out.append((start, prev))
                start = None
                continue
            if start is None:
                start = i
            prev = i
        if start is not None:
            out.append((start, prev))
        return out

    def name(self):
        """The name after the kind word: 'sq' for 'part sq[8 * rank + file]: ...'. '' if none."""
        sig = self.sig()
        if len(sig) > 1 and self.toks[sig[1]].kind == 'name':
            return self.toks[sig[1]].text
        return ''

    def value(self):
        """(first, last) token indices of the value after the first ':' of the first item ('part x: VALUE'), or None."""
        items = self.items()
        if not items:
            return None
        a, b = items[0]
        depth = 0
        for i in range(a, b + 1):
            t = self.toks[i]
            if t.kind == 'op' and t.text in '([{':
                depth += 1
            elif t.kind == 'op' and t.text in ')]}':
                depth -= 1
            elif depth == 0 and t.kind == 'op' and t.text == ':':
                rest = [j for j in range(i + 1, b + 1) if not is_blank(self.toks[j])]
                return (rest[0], rest[-1]) if rest else None
        return None

    def settings(self):
        """The settings after the first item: {key: (first, last)} token indices of the value; the item's index in order."""
        out = {}
        for a, b in self.items()[1:]:
            if self.toks[a].kind == 'name':
                nxt = [j for j in range(a + 1, b + 1) if not is_blank(self.toks[j])]
                if nxt and self.toks[nxt[0]].text == ':' and len(nxt) > 1:
                    out[self.toks[a].text] = (nxt[1], nxt[-1])
        return out

    def value_text(self):
        v = self.value()
        return text_of(self.toks[v[0]:v[1] + 1]) if v else ''

    def setting_text(self, key):
        s = self.settings().get(key)
        return text_of(self.toks[s[0]:s[1] + 1]) if s else None

    def replace(self, first, last, text):
        """Put text where the tokens first..last (inclusive) were."""
        self.toks[first:last + 1] = tokenize(text)

    def append_item(self, text):
        """Add ', text' after the last thing that is code, before its comment."""
        last = self.sig()[-1]
        self.toks[last + 1:last + 1] = tokenize(', ' + text)

    def call_name(self):
        """The name of the call the value is ('box' for 'box(...)'), or '' when the value is not a call."""
        v = self.value()
        if v and self.toks[v[0]].kind == 'name':
            nxt = [j for j in range(v[0] + 1, v[1] + 1) if not is_blank(self.toks[j])]
            if nxt and self.toks[nxt[0]].text == '(':
                return self.toks[v[0]].text
        return ''


class Doc:
    def __init__(self, text, name='', state=False):
        self.name = name
        self.state = state                # a state file: things at the top, no world
        self.things = []
        self.tail = []                    # the lines after the last thing
        self.notes = []                   # what was left unconverted, one line each
        self.zones = []                   # (file, line, name) of each area made a zone
        self.wrapped = 0                  # boxes wrapped in move (rule 9)
        self.moved_at = 0                 # shapes whose at: became a move (rule 8)
        self.listed = 0                   # union and difference calls turned from a pair into a list (rule 10)
        self.materials = material_calls()
        self.lights = light_calls()
        self.read(text)

    def note(self, thing, what):
        self.notes.append('%s:%d: %s' % (self.name, thing.number, what))

    def read(self, text):
        """The lines as the old lexer reads them: a thing goes on while a bracket is open or a line ends in ','; a line that begins a
        'part' no deeper than the thing it would go on is a new thing (the lexer's own recovery)."""
        lines = text.split('\n')
        if lines and lines[-1] == '':
            lines.pop()
        lead = []
        cur = None
        depth = 0
        for n, raw in enumerate(lines, 1):
            stripped = raw.strip()
            code = code_of(raw).strip()
            indent = len(raw) - len(raw.lstrip(' '))
            if cur is not None and code and (depth > 0 or cur['comma']) and indent <= cur['indent'] and re.match(r'part\b', stripped):
                self.add(cur)
                cur = None
            if cur is None:
                if not code:
                    lead.append(raw)
                    continue
                cur = {'lead': lead, 'indent': indent, 'lines': [], 'number': n, 'comma': False}
                lead = []
                depth = 0
            cur['lines'].append(raw)
            if code:
                loop = len(cur['lines']) == 1 and re.match(r'each\b', code) and code.endswith('{')
                body = code[:-1] if loop else code
                if not loop and code.endswith('{') and re.match(r'(%s)\b' % '|'.join(KIND_WORDS), cur['lines'][0].strip()):
                    # a header of the new form ('part x {'): its '{' opens the block of its children, not a bracket of the line
                    if depth + bracket_delta(code[:-1]) <= 0:
                        body = code[:-1]
                depth += bracket_delta(body)
                cur['comma'] = code.endswith(',')
                if depth <= 0 and not cur['comma']:
                    self.add(cur)
                    cur = None
        if cur is not None:
            self.add(cur)
        self.tail = lead

    def add(self, cur):
        self.things.append(Thing(cur['lead'], cur['indent'], cur['lines'], cur['number']))

    def link(self):
        """Work out each thing's parent and children from the indentation. A loop's closing '}' ends the loop, not a child."""
        stack = []
        for t in self.things:
            t.parent = None
            t.children = []
        for t in self.things:
            while stack and stack[-1].indent >= t.indent:
                stack.pop()
            if stack and t.word != '}':
                t.parent = stack[-1]
                stack[-1].children.append(t)
            if t.word != '}':
                stack.append(t)

    def live(self):
        return [t for t in self.things if not t.deleted]


# ---- what the vocabulary says a call makes

def vocab_calls(kind, fallback):
    """The names of the calls the vocabulary (partbuild/vocab.list) says return a kind: 'Material' or 'Light'."""
    names = set(fallback)
    path = REPO / 'partbuild' / 'vocab.list'
    if path.exists():
        for line in path.read_text(encoding='utf-8').split('\n'):
            cols = [c.strip() for c in line.split('|')]
            if len(cols) > 2 and cols[1] == kind and re.fullmatch(r'\w+', cols[0]):
                names.add(cols[0])
    return names


def material_calls():
    return vocab_calls('Material', MATERIAL_FALLBACK)


def light_calls():
    return vocab_calls('Light', LIGHT_FALLBACK)


def starts_value(thing, calls):
    """Is the thing's value a call in calls, or a '[...]' of them (a material with modifiers)?"""
    v = thing.value()
    if not v:
        return False
    if thing.toks[v[0]].text == '[':
        return True
    return thing.call_name() in calls


def is_material_definition(thing):
    """A thing that defines a material: under a 'materials' folder, with a material for its value."""
    p = thing.parent
    return bool(p and p.name() == 'materials' and p.value() is None and p.word in ('part', 'folder') and thing.word in ('part', 'material'))


# ---- the rules. Each takes the Doc and edits it; RULES is the order they run in.

def rule_5_solid(doc):
    """`solid(self, derived)` is deleted: a part is solid unless it says `solid: false`. Other `solid(self, ...)` lines stay."""
    for t in doc.live():
        if t.word == 'solid' and re.fullmatch(r'solid\(self,derived\)', t.code()):
            t.deleted = True
    drop_deleted(doc)


def drop_deleted(doc):
    """Take the deleted things out; their comment lines before them go to the next thing."""
    keep = []
    pending = []
    for t in doc.things:
        if t.deleted:
            pending += t.lead
            continue
        if pending:
            t.lead = pending + t.lead
            pending = []
        keep.append(t)
    doc.tail = pending + doc.tail
    doc.things = keep
    doc.link()


def rule_4_box(doc):
    """`box(x: a ..= b, y: c ..= d, z: e ..= f)` is `box(width: b - a, height: d - c, depth: f - e)`, and the box's bottom centre
    ((a + b) / 2, c, (e + f) / 2) is added to the part's `at:`. A bound that is an expression is written as an expression (the part
    line allows + - * / of what is known at load), and made plainer only where that is exact: numbers worked out, and a pair of
    bounds that differ by a plain number (`s - 0.25 ..= s + 0.25`) is the number wide and centred on `s`. A part with a `rotation:`
    takes the centre turned by it where that is exact. A box on any other turned or scaled part, or one whose `at:` is not three
    values, is left for rule 9 (wrapped in `move`). A range that runs backward stays old, and is noted."""
    for t in doc.live():
        if t.word not in ('part', 'material', 'light') or t.call_name() != 'box':
            continue
        v = t.value()
        text = text_of(t.toks[v[0]:v[1] + 1])
        ranges = box_ranges(text)
        if ranges is None:
            if 'x:' in text and '..=' in text:
                doc.note(t, 'box(x: ..) whose ranges could not be read, left in the old form')
            continue
        if any(lo.num is not None and hi.num is not None and hi.num < lo.num for lo, hi in ranges):
            doc.note(t, 'box(x: ..) with a range that runs backward, left in the old form (it is a mistake the reader reports)')
            continue
        settings = t.settings()
        if (FRAME_SETTINGS - {'rotation'}) & set(settings):
            continue                       # rule 9 wraps it in move(...), which is exact on a scaled or turned frame
        sizes, centre = [], []
        for (lo, hi), mid in zip(ranges, (True, False, True)):
            size, centre_of = span(lo, hi, mid)
            sizes.append(size)
            centre.append(centre_of)
        if 'rotation' in settings:
            s = settings['rotation']
            turned_centre = rotate_centre(text_of(t.toks[s[0]:s[1] + 1]), centre)
            if turned_centre is None:
                continue                   # rule 9 wraps it in move(...)
            centre = turned_centre
        if 'at' in settings:
            s = settings['at']
            parts = tuple_items(text_of(t.toks[s[0]:s[1] + 1]))
            if parts is None or len(parts) != 3:
                continue                   # rule 9 wraps it in move(...)
            at = tuple(add(Ex.of(p), c) for p, c in zip(parts, centre))
            t.replace(s[0], s[1], '(%s)' % ', '.join(x.text() for x in at))
        elif any(not c.is_zero() for c in centre):
            t.append_item('at: (%s)' % ', '.join(c.text() for c in centre))
        t.replace(v[0], v[1], 'box(width: %s, height: %s, depth: %s)' % tuple(x.text() for x in sizes))


# ---- the values of a box's bounds: a plain number (a Fraction, worked out exactly) or an expression (its text)

class Ex:
    """A value of a part line: `num` (a Fraction) when it is a plain number, else `src`, the text of an expression."""
    def __init__(self, num=None, src=None):
        self.num = num
        self.src = src

    @staticmethod
    def of(text):
        text = ' '.join(text.split())
        n = constant(text)
        return Ex(num=n) if n is not None else Ex(src=text)

    def is_zero(self):
        return self.num is not None and self.num == 0

    def text(self):
        return num(self.num) if self.num is not None else self.src

    def additive(self):
        """Does the text have a + or - outside brackets (so a product or a minus needs brackets round it)?"""
        return self.num is None and top_level_sign(self.src) is not None or self.num is not None and self.num < 0


def top_level_sign(src):
    """The index in src of a '+' or '-' outside brackets (a leading minus included), or None."""
    depth = 0
    for i, c in enumerate(src):
        if c in '([{':
            depth += 1
        elif c in ')]}':
            depth -= 1
        elif depth == 0 and c in '+-':
            return i
    return None


def constant(text):
    """The exact value of text when it is only decimal numbers with + - * and brackets, else None."""
    toks = [t.text for t in tokenize(text) if not is_blank(t)]
    pos = [0]

    def peek():
        return toks[pos[0]] if pos[0] < len(toks) else None

    def take():
        pos[0] += 1
        return toks[pos[0] - 1]

    def atom():
        t = peek()
        if t == '-':
            take()
            return -atom()
        if t == '(':
            take()
            x = expr()
            if take() != ')':
                raise ValueError
            return x
        if t is not None and re.fullmatch(r'\d+(\.\d+)?', t):
            take()
            return Fraction(t)
        raise ValueError

    def term():
        x = atom()
        while peek() == '*':
            take()
            x *= atom()
        return x

    def expr():
        x = term()
        while peek() in ('+', '-'):
            x = x + term() if take() == '+' else x - term()
        return x

    try:
        x = expr()
        return x if pos[0] == len(toks) else None
    except (ValueError, IndexError):
        return None


def paren(x):
    return '(%s)' % x.text() if x.additive() else x.text()


def add(p, q):
    """p + q, worked out where both are plain numbers, a zero left out."""
    if p.num is not None and q.num is not None:
        return Ex(num=p.num + q.num)
    if q.is_zero():
        return p
    if p.is_zero():
        return q
    if q.num is not None and q.num < 0:
        return Ex(src='%s - %s' % (p.text(), num(-q.num)))
    return Ex.of('%s + %s' % (p.text(), q.text())) if not q.text().startswith('-') else Ex(src='%s - %s' % (p.text(), q.text()[1:].strip()))


def sub(b, a):
    """b - a, worked out where both are plain numbers."""
    if a.num is not None:
        return add(b, Ex(num=-a.num))
    if b.is_zero():
        return Ex(src='-' + paren(a))
    return Ex(src='%s - %s' % (b.text(), paren(a)))


def split_constant(x):
    """(rest, c): the expression x as `rest + c` with c a plain number at its end, or (x, 0)."""
    if x.num is not None:
        return None
    m = re.fullmatch(r'(.+?)\s*([+-])\s*(\d+(?:\.\d+)?)', x.src)
    if m and bracket_delta(m.group(1)) == 0:
        return Ex.of(m.group(1)), Fraction(m.group(3)) * (1 if m.group(2) == '+' else -1)
    return x, Fraction(0)


def span(lo, hi, middle):
    """(size, centre) of the bounds lo ..= hi: the size hi - lo, and the middle of them when `middle` (x and z) or lo (y: the bottom)."""
    if lo.num is not None and hi.num is not None:
        return Ex(num=hi.num - lo.num), (Ex(num=(lo.num + hi.num) / 2) if middle else lo)
    a, b = split_constant(lo), split_constant(hi)
    if a and b and a[0].text() == b[0].text() and (a[1] != 0 or b[1] != 0):
        # s + c1 ..= s + c2: c2 - c1 wide, and the middle is s plus the middle of c1 and c2
        return Ex(num=b[1] - a[1]), (add(a[0], Ex(num=(a[1] + b[1]) / 2)) if middle else lo)
    size = sub(hi, lo)
    if not middle:
        return size, lo
    total = add(lo, hi)
    return size, Ex(src='(%s) / 2' % total.text() if total.additive() else '%s / 2' % total.text())


def box_ranges(text):
    """[(lo, hi)] for x, y, z of the text `box(x: a ..= b, y: c ..= d, z: e ..= f)` as Ex values, or None if it is not that."""
    toks = tokenize(text)
    sig = [t for t in toks if not is_blank(t)]
    if len(sig) < 4 or sig[0].text != 'box' or sig[1].text != '(' or sig[-1].text != ')':
        return None
    args = split_top(text.strip()[text.index('(') + 1:-1])
    if args is None or len(args) != 3:
        return None
    out = []
    for arg, key in zip(args, 'xyz'):
        m = re.match(r'\s*%s\s*:(.*)' % key, arg, re.S)
        if not m:
            return None
        bounds = split_top(m.group(1), '..=')
        if bounds is None or len(bounds) != 2 or not all(b.strip() and is_sum_of_values(b) for b in bounds):
            return None
        out.append((Ex.of(bounds[0]), Ex.of(bounds[1])))
    return out


def is_sum_of_values(text):
    """Is the text numbers, names, brackets and + - * / only, each value following an operator (no `1 lux`: a bound with a unit or
    two values side by side is not turned into sums, it is left as written)?"""
    prev = None
    for t in tokenize(text):
        if is_blank(t):
            continue
        if t.kind in ('num', 'name') and prev in ('num', 'name', ')'):
            return False
        prev = t.kind if t.kind in ('num', 'name') else t.text
        if t.kind in ('str', 'comment'):
            return False
    return True


def split_top(text, sep=','):
    """text split at sep outside brackets and quotes, or None if its brackets do not match."""
    out, depth, start, i = [], 0, 0, 0
    quoted = False
    while i < len(text):
        c = text[i]
        if c == '"':
            quoted = not quoted
        elif not quoted:
            if c in '([{':
                depth += 1
            elif c in ')]}':
                depth -= 1
            elif depth == 0 and text.startswith(sep, i):
                out.append(text[start:i])
                i += len(sep)
                start = i
                continue
        i += 1
    if depth != 0:
        return None
    out.append(text[start:])
    return out


def tuple_items(text):
    """The items of a value written `(a, b, c)`, or None if the value is not one bracketed list."""
    text = text.strip()
    if not (text.startswith('(') and text.endswith(')')):
        return None
    inner = text[1:-1]
    if split_top(inner, ',') is None or bracket_delta(inner) != 0:
        return None
    # the first '(' must close at the very end
    depth = 0
    for i, c in enumerate(text):
        depth += c == '('
        depth -= c == ')'
        if depth == 0 and i < len(text) - 1:
            return None
    return [p.strip() for p in split_top(inner, ',')]


ROTATION = re.compile(r'rotation\(\s*(%s)\s*deg\s*(?:,\s*about:\s*\(\s*(%s)\s*,\s*(%s)\s*,\s*(%s)\s*\))?\s*\)' % ((r'-?\d+(?:\.\d+)?',) * 4))


def rotate_centre(text, centre):
    """The centre (three Ex) turned by `rotation(N deg)` or `rotation(N deg, about: (x, y, z))`, when that is exact: the centre is
    plain numbers, and it lies on the axis or the turn is a whole number of quarter turns about an axis along x, y or z. Else None."""
    m = ROTATION.fullmatch(' '.join(text.split()))
    if not m or any(c.num is None for c in centre):
        return None
    angle = Fraction(m.group(1))
    axis = tuple(Fraction(m.group(i)) for i in (2, 3, 4)) if m.group(2) is not None else (Fraction(0), Fraction(1), Fraction(0))
    if axis == (0, 0, 0):
        return None
    v = tuple(c.num for c in centre)
    cross = (axis[1] * v[2] - axis[2] * v[1], axis[2] * v[0] - axis[0] * v[2], axis[0] * v[1] - axis[1] * v[0])
    if cross == (0, 0, 0):
        return centre                      # on the axis: the turn does not move it
    quarters = angle / 90
    if quarters.denominator != 1 or sorted(abs(x) for x in axis) != [0, 0, max(abs(x) for x in axis)]:
        return None
    k = int(quarters) % 4
    unit = tuple(x / max(abs(y) for y in axis) for x in axis)
    cos, sin = (1, 0, -1, 0)[k], (0, 1, 0, -1)[k]
    dot = sum(a * b for a, b in zip(unit, v))
    ucross = (unit[1] * v[2] - unit[2] * v[1], unit[2] * v[0] - unit[0] * v[2], unit[0] * v[1] - unit[1] * v[0])
    return [Ex(num=v[i] * cos + ucross[i] * sin + unit[i] * dot * (1 - cos)) for i in range(3)]


def num(x):
    """A Fraction of tenths and the like as the plainest decimal text: 1.5, -0.25, 3."""
    d = x.denominator
    while d % 2 == 0:
        d //= 2
    while d % 5 == 0:
        d //= 5
    if d != 1:
        raise ValueError('%s has no exact decimal' % x)
    places = 0
    while (x * 10 ** places).denominator != 1:
        places += 1
    s = str(abs(int(x * 10 ** places))).rjust(places + 1, '0')
    s = s[:len(s) - places] + ('.' + s[len(s) - places:] if places else '')
    return ('-' if x < 0 else '') + s


def vec(v):
    return '(%s)' % ', '.join(num(x) for x in v)


# ---- rules 7-9: one way to say "where" (Jon, 21 Dec)

SHAPE_CALLS = {'box', 'sphere', 'cylinder', 'cone', 'capsule', 'torus', 'ellipsoid', 'disc', 'uvSphere'}


def find_calls(thing, names):
    """[(name, first, open, close)]: the token indices of each call `NAME(...)` of the thing (NAME in names, not after a '.'), left
    to right. A call with a comment inside is left out."""
    out = []
    toks = thing.toks
    for i, t in enumerate(toks):
        if t.kind != 'name' or t.text not in names:
            continue
        j = i + 1
        while j < len(toks) and toks[j].kind in ('ws', 'nl'):
            j += 1
        if j >= len(toks) or toks[j].text != '(':
            continue
        k = i - 1
        while k >= 0 and toks[k].kind in ('ws', 'nl'):
            k -= 1
        if k >= 0 and toks[k].text == '.':
            continue
        depth = 0
        end = None
        for m in range(j, len(toks)):
            if toks[m].kind == 'op' and toks[m].text in '([{':
                depth += 1
            elif toks[m].kind == 'op' and toks[m].text in ')]}':
                depth -= 1
                if depth == 0:
                    end = m
                    break
        if end is None or any(toks[x].kind == 'comment' for x in range(j, end)):
            continue
        out.append((t.text, i, j, end))
    return out


def take_at(call_text):
    """(the call without its `at: p` argument, p) for a call written `name(a, b, at: p)`, or None if it has no such argument."""
    inner = call_text[call_text.index('(') + 1:call_text.rindex(')')]
    args = split_top(inner)
    if args is None:
        return None
    keep, at = [], None
    for a in args:
        m = re.match(r'\s*at\s*:(.*)', a, re.S)
        if m and at is None:
            at = ' '.join(m.group(1).split())
        else:
            keep.append(a.strip())
    if at is None:
        return None
    return '%s(%s)' % (call_text[:call_text.index('(')], ', '.join(keep)), at


def rule_7_zone(doc):
    """`area(self, SHAPE)` is a zone line in the same braces: `zone NAME: SHAPE', at: p;` where SHAPE' is the shape without its
    `at:` and p that point (no `at:` if it had none). NAME is the part's name and `Zone` (`lampZone`). Nothing refers to an area
    by name: its events go to `self`, the part."""
    for t in doc.live():
        if t.word != 'area':
            continue
        sig = t.sig()
        m = re.fullmatch(r'area\(self,(.*)\)', text_of(t.toks[sig[0]:sig[-1] + 1]), re.S)
        if not m or t.parent is None or not t.parent.name():
            doc.note(t, 'area(...) that is not `area(self, SHAPE)` in a named part, left in the old form')
            continue
        shape = ' '.join(m.group(1).split())
        got = take_at(shape)
        shape, at = got if got else (shape, None)
        name = t.parent.name() + 'Zone'
        t.replace(sig[0], sig[-1], 'zone %s: %s%s' % (name, shape, ', at: %s' % at if at else ''))
        t.word = 'zone'
        doc.zones.append((doc.name, t.number, name))


def rule_8_shape_at(doc):
    """A shape that carries `at: p` inside its call, `sphere(radius: r, at: p)`, is `move(sphere(radius: r), by: p)`: the same
    place, exact even on a part that is turned. (On an area the point goes to the zone line: rule 7.)"""
    for t in doc.live():
        if t.word == 'zone':
            continue
        for name, i, j, m in reversed(find_calls(t, SHAPE_CALLS)):
            got = take_at(text_of(t.toks[i:m + 1]))
            if got:
                t.replace(i, m, 'move(%s, by: %s)' % got)
                doc.moved_at += 1


def rule_9_box_in_move(doc):
    """Every range box left, `box(x: a ..= b, y: c ..= d, z: e ..= f)`, wherever it stands (inside join, union, let, var, move, turn,
    or a part's own box that rule 4 could not put in `at:`), is `move(box(width: b - a, height: d - c, depth: f - e), by:
    ((a + b) / 2, c, (e + f) / 2))`: the new box stands on its bottom centre, which is exactly where the range put it. Plain
    numbers are worked out exactly (as in rule 4), else it is written as an expression. A box whose centre is the origin is the bare
    `box(...)`. A range that runs backward, or a bound the reader reports (a unit, two values), stays: a mistake world's own mistake."""
    for t in doc.live():
        for name, i, j, m in reversed(find_calls(t, {'box'})):
            ranges = box_ranges(text_of(t.toks[i:m + 1]))
            if ranges is None or any(lo.num is not None and hi.num is not None and hi.num < lo.num for lo, hi in ranges):
                continue
            sizes, centre = [], []
            for (lo, hi), mid in zip(ranges, (True, False, True)):
                size, centre_of = span(lo, hi, mid)
                sizes.append(size)
                centre.append(centre_of)
            box = 'box(width: %s, height: %s, depth: %s)' % tuple(x.text() for x in sizes)
            if any(not c.is_zero() for c in centre):
                box = 'move(%s, by: (%s))' % (box, ', '.join(c.text() for c in centre))
            t.replace(i, m, box)
            doc.wrapped += 1


def pair_boolean(thing):
    """The last call `union(a, b)`, `difference(a, b)` of the thing written as a pair (two shapes by position, then perhaps a
    crease), as (first, close, new text), or None if there is none."""
    for name, i, j, m in reversed(find_calls(thing, {'union', 'difference'})):
        inner = text_of(thing.toks[j + 1:m])
        args = split_top(inner)
        if args is None:
            continue
        args = [a.strip() for a in args]
        plain = [a for a in args if a and not re.match(r'[A-Za-z_]\w*\s*:(?!:)', a)]
        labelled = [a for a in args if a and a not in plain]
        if len(plain) == 3:
            labelled.append('crease: ' + plain.pop())      # the old third position was the crease
        if len(plain) != 2:
            continue
        return i, m, '%s(%s)' % (name, ', '.join(['[%s]' % ', '.join(plain)] + labelled))
    return None


def rule_10_boolean_lists(doc):
    """`union(a, b)`, `difference(a, b)` (and a crease, `union(a, b, crease: 1)`) take their shapes as one list: `union([a, b])`,
    `union([a, b], crease: 1)`. A call inside another is done innermost last-first, so each is read again after the one before.
    `intersection([a, b])` is new and has no old form."""
    for t in doc.live():
        while True:
            got = pair_boolean(t)
            if got is None:
                break
            i, m, text = got
            t.replace(i, m, text)
            doc.listed += 1


def rule_0_not_solid(doc):
    """Water, glows, fire and the sky say `solid: false` (a part is solid unless it says so), as the last setting: a part whose
    material is glow, water, pondWater, sea or sky, or whose shape is islandSea(...) or water(...). Not a material's own
    definition, and not a part named grass (the ground, in chess and first). A material the world itself defines with `water(...)`
    (pamela-water's fall, pool and mist) is water too."""
    names = list(NOT_SOLID_MATERIALS)
    for t in doc.live():
        if is_material_definition(t) and t.call_name() == 'water' and t.name():
            names.append(re.escape(t.name()))
    for t in doc.live():
        if t.word != 'part' or is_material_definition(t) or t.name() == 'grass' or 'solid' in t.settings():
            continue
        material = t.setting_text('material') or ''
        if re.search(r'\bmaterials\.(%s)\b' % '|'.join(names), material) or t.call_name() in NOT_SOLID_SHAPES:
            t.append_item('solid: false')


def rule_3_matte(doc):
    """`plain(` becomes `matte(`."""
    for t in doc.live():
        for i in range(len(t.toks) - 1):
            if t.toks[i].kind == 'name' and t.toks[i].text == 'plain' and next_sig(t, i) == '(':
                t.toks[i] = Tok('name', 'matte')


def next_sig(thing, i):
    for j in range(i + 1, len(thing.toks)):
        if not is_blank(thing.toks[j]):
            return thing.toks[j].text
    return ''


def rule_2_kind_words(doc):
    """The top part is `world`; a part under a `materials` folder with a material for its value is `material`, and the folder
    `folder materials`; a part whose value is a light is `light`; `arrivals` is `folder arrivals` and each part in it `arrival`.
    Every other part stays `part`."""
    if not doc.state:
        top = [t for t in doc.live() if t.parent is None and t.word == 'part']
        if len(top) == 1 and doc.live()[0] is top[0]:
            top[0].set_word('world')
    for t in doc.live():
        if t.word != 'part':
            continue
        if t.name() == 'materials' and t.value() is None and t.children:
            t.set_word('folder')
        elif t.name() == 'arrivals' and t.value() is None and t.children and t.parent and t.parent.word == 'world':
            t.set_word('folder')
        elif t.parent and t.parent.word == 'folder' and t.parent.name() == 'arrivals':
            t.set_word('arrival')
        elif t.parent and t.parent.word == 'folder' and t.parent.name() == 'materials' and starts_value(t, doc.materials):
            t.set_word('material')
        elif t.call_name() in doc.lights:
            t.set_word('light')


def rule_1_blocks(doc):
    """A thing that holds others ends with `{` and has its `}` on a line of its own, indented as it was; a thing that holds
    nothing ends with `;`. A fn ends at its own `}`, and a loop (`each ... {`) has its braces already. The line's comment stays
    after the `{` or `;`."""
    for t in doc.live():
        t.ending = ''
        if t.word in ('}', 'fn', 'each') or t.term is not None:       # a thing already in the new form has its ending
            continue
        if t.word == 'on' and len(t.sig()) > 1 and t.toks[t.sig()[1]].kind == 'name':
            continue                                                   # `on name(...) { }`, the new form of an event
        if bracket_delta(text_of([k for k in t.toks if k.kind != 'comment'])) > 0:
            # a bracket that is never closed (a mistake world's fixture, to the end of the file): there is no end to put a ';' after
            doc.note(t, 'a bracket that is never closed, left as it was')
            continue
        t.ending = '{' if t.children else ';'
        if t.children and not opens_block(t):
            doc.note(t, 'holds others, but what ends its line cannot be followed by a brace')
            t.ending = ';'


def opens_block(thing):
    """Can a '{' follow the last token of the line? (The reader takes it for a block after a name, number, text, ')' or ']'.)"""
    last = thing.toks[thing.sig()[-1]]
    return last.kind in ('name', 'num', 'str') or last.text in (')', ']')


def rule_6_bare_if(doc):
    """`material: if a { b } else { c }` is written as it is. An earlier run of this converter put brackets round it, because the
    reader then took the '{' after a value for a block; the reader is fixed, so those brackets come off again."""
    for t in doc.live():
        if t.word not in KIND_WORDS:
            continue
        for key, (a, b) in sorted(t.settings().items(), key=lambda kv: -kv[1][0]):
            sig = [i for i in range(a, b + 1) if not is_blank(t.toks[i])]
            if len(sig) > 3 and t.toks[sig[0]].text == '(' and t.toks[sig[1]].text == 'if' and t.toks[sig[-1]].text == ')' \
                    and bracket_delta(text_of(t.toks[sig[0]:sig[-1] + 1])) == 0 and closes_at_end(t.toks, sig):
                t.toks[sig[-1]:sig[-1] + 1] = []
                t.toks[sig[0]:sig[0] + 1] = []


def closes_at_end(toks, sig):
    """Does the bracket opening at sig[0] close at sig[-1] (and not before)?"""
    depth = 0
    for i in sig[:-1]:
        depth += toks[i].text in ('(', '[', '{')
        depth -= toks[i].text in (')', ']', '}')
        if depth == 0:
            return False
    return True


RULES = [rule_5_solid, rule_7_zone, rule_4_box, rule_8_shape_at, rule_9_box_in_move, rule_10_boolean_lists, rule_0_not_solid, rule_3_matte, rule_2_kind_words, rule_1_blocks, rule_6_bare_if]


# ---- Guide 2 rules (W588): run only with --guide2, until the row that moves the worlds over (G) makes them the default.
# They work on a file that the RULES above have already rewritten. A rule that cannot convert a use exactly leaves it and lists it.

CALC_TYPES = {'bool', 'number', 'fraction', 'length', 'angle', 'turnRate', 'speed', 'acceleration'}   # what a calc can have today
TURN_SETTINGS = ('rotation', 'turn', 'facing')
NUMBER = r'-?\d+(?:\.\d+)?'
METRES = {None: Fraction(1), 'm': Fraction(1), 'cm': Fraction(1, 100), 'mm': Fraction(1, 1000)}
LENGTH = re.compile(r'(%s)(?:\s*(m|cm|mm))?' % NUMBER)
SECONDS = re.compile(r'(?:sim\(\s*(%s)\s*s\s*\)|(%s)\s*s)' % (NUMBER, NUMBER))
TURN_KEY = re.compile(r'rotation\(\s*(%s)\s*deg\s*(?:,\s*about:\s*(\([^()]*\)))?\s*\)' % NUMBER)


def code_toks(thing):
    """The thing's code without its comments."""
    return text_of(t for t in thing.toks if t.kind != 'comment')


def raw(thing):
    """The thing's code as written (spaces kept), without its ';' and comments."""
    sig = thing.sig()
    return text_of(t for t in thing.toks[sig[0]:sig[-1] + 1] if t.kind != 'comment')


def call_args(text, name):
    """The arguments of the text `name(a, b)` (all of it), or None."""
    m = re.fullmatch(r'\s*%s\s*\((.*)\)\s*' % name, text, re.S)
    if not m or split_top(m.group(1)) is None or bracket_delta(m.group(1)) != 0:
        return None
    return [a.strip() for a in split_top(m.group(1))]


def in_each(thing):
    while thing:
        if thing.word == 'each':
            return True
        thing = thing.parent
    return False


def find_part(doc, path):
    """The one part the dotted path names from the world ('pond.fish1'), or None: not a part of this file, or one of an array."""
    top = [t for t in doc.live() if t.parent is None and t.word == 'world']
    if len(top) != 1:
        return None
    node = top[0]
    for seg in path.split('.'):
        found = [c for c in node.children if not c.deleted and c.word in KIND_WORDS and c.name() == seg]
        if len(found) != 1:
            return None
        node = found[0]
        sig = node.sig()
        if len(sig) > 2 and node.toks[sig[2]].text == '[':
            return None
    return node


def declares(part, name):
    return any(c.name() == name for c in part.children)


def delete_thing(doc, thing, comment_to=None):
    """Take the thing out. The comment lines before it go to what follows; its own comment goes to comment_to."""
    i = doc.things.index(thing)
    if i + 1 < len(doc.things):
        doc.things[i + 1].lead = thing.lead + doc.things[i + 1].lead
    else:
        doc.tail = thing.lead + doc.tail
    doc.things.pop(i)
    if thing.parent:
        thing.parent.children.remove(thing)
    note = ' '.join(t.text for t in thing.toks if t.kind == 'comment')
    if note and comment_to is not None:
        comment_to.toks += [Tok('ws', '  '), Tok('comment', note)]


def add_lines(doc, part, lines):
    """Put each text as a thing at the end of the part's block, making the block ('{' for its ';', and a '}') if it has none."""
    i = doc.things.index(part)
    if part.term is not None and part.term.text == ';':
        k = next(k for k, t in enumerate(part.toks) if t is part.term)
        part.term.text = '{'
        part.toks[k:k] = [Tok('ws', ' ')]
        doc.things.insert(i + 1, Thing([], part.indent, [' ' * part.indent + '}'], part.number))
    j = i + 1
    while not (doc.things[j].word == '}' and doc.things[j].indent == part.indent):
        j += 1
    made = []
    for text in lines:
        new = Thing([], part.indent + 2, [' ' * (part.indent + 2) + text], part.number)
        new.parent = part
        part.children.append(new)
        made.append(new)
    doc.things[j:j] = made
    return made


def guide2_pbr(doc):
    """`physical(` becomes `pbr(`."""
    for t in doc.live():
        for i in range(len(t.toks)):
            before = next((t.toks[k].text for k in range(i - 1, -1, -1) if not is_blank(t.toks[k])), '')
            if t.toks[i].kind == 'name' and t.toks[i].text == 'physical' and next_sig(t, i) == '(' and before != '.':
                t.toks[i] = Tok('name', 'pbr')


def field_parts(thing):
    """(name, type, value, the other items) of `field NAME: T = V, ...`, or None."""
    items = thing.items()
    if not items:
        return None
    a, b = items[0]
    m = re.fullmatch(r'field\s+(\w+)\s*:\s*(\w+)\s*=\s*(.*)', text_of(thing.toks[a:b + 1]), re.S)
    if not m:
        return None
    return m.group(1), m.group(2), m.group(3).strip(), [text_of(thing.toks[x:y + 1]) for x, y in items[1:]]


def rewrite_code(thing, text):
    """Put text where the thing's code is, keeping its ';' and its comment."""
    sig = thing.sig()
    thing.replace(sig[0], sig[-1], text)
    thing.word = thing.first_word()


def is_mutable(options):
    return any(re.match(r'mutable\s*:\s*true', x) for x in options)


def guide2_derive(doc):
    """`derive(field, F)` becomes the field's line as `calc field: T = F`; `derive(tint, F)` (or a child's) becomes `tint: F` on
    the part's own line."""
    derives = [(t, call_args(raw(t), 'derive')) for t in doc.live() if t.word == 'derive']
    writers = {}                                                        # (part, setting or field) -> the derives that write it
    for t, args in derives:
        if not args or len(args) != 2 or not t.parent:
            continue
        m = re.fullmatch(r'(?:(\w+)\.)?(\w+)', args[0])
        if not m:
            continue
        part = t.parent if m.group(1) is None else next((c for c in t.parent.children if c.name() == m.group(1)), None)
        writers.setdefault((part, m.group(2)), []).append(t)
    for t, args in derives:
        m = re.fullmatch(r'(?:(\w+)\.)?(\w+)', args[0]) if args and len(args) == 2 and t.parent else None
        if not m:
            doc.note(t, 'derive(...) that is not `derive(target, formula)` in a part, left')
            continue
        target, formula = args
        part = t.parent if m.group(1) is None else next((c for c in t.parent.children if c.name() == m.group(1)), None)
        if len(writers[(part, m.group(2))]) != 1:
            doc.note(t, 'derive(%s, ...): more than one derive writes it, left' % target)
            continue
        if m.group(2) == 'tint':
            if part is None or part.word != 'part' or part.value() is None or 'tint' in part.settings():
                doc.note(t, 'derive(%s, ...): no part with a shape and no tint: of its own to put it on, left' % target)
            elif m.group(1) and re.search(r'\bself\b', formula):
                doc.note(t, 'derive(%s, ...) reads self, which would mean the child there, left' % target)
            else:
                part.append_item('tint: ' + formula)
                delete_thing(doc, t, part)
            continue
        field = next((c for c in t.parent.children if c.word == 'field' and c.name() == target), None)
        got = field_parts(field) if field else None
        if not got or got[1] not in CALC_TYPES or is_mutable(got[3]) \
                or any(not re.match(r'(mutable|lives)\s*:', x) for x in got[3]):
            doc.note(t, 'derive(%s, ...): not a field of this part a calc can take, left' % target)
            continue
        rest = [x for x in got[3] if not x.startswith('mutable')]
        rewrite_code(field, ', '.join(['calc %s: %s = %s' % (got[0], got[1], formula)] + rest))
        delete_thing(doc, t, field)


def guide2_field(doc):
    """`field N: T = V, mutable: true` becomes `var N: T = V`; without mutable, `let N: T = V`. Other options stay."""
    for t in doc.live():
        if t.word != 'field':
            continue
        got = field_parts(t)
        opts = got[3] if got else []
        if not got or any(not re.match(r'(mutable\s*:\s*(true|false)|lives\s*:\s*\w+)$', x) for x in opts):
            doc.note(t, 'field line not of the form `field N: T = V, mutable:, lives:`, left')
        elif t.parent and any(d.word == 'derive' and (call_args(raw(d), 'derive') or [''])[0] == got[0] for d in t.parent.children):
            doc.note(t, 'field %s is written by a derive that was left, so it is left too' % got[0])
        else:
            word = 'var' if is_mutable(opts) else 'let'
            rest = [x for x in opts if not x.startswith('mutable')]
            rewrite_code(t, ', '.join(['%s %s: %s = %s' % (word, got[0], got[1], got[2])] + rest))


def event_of(thing):
    """(trigger, action) of `on(trigger, action)`, or None."""
    args = call_args(raw(thing), 'on') if thing.word == 'on' else None
    return args if args and len(args) == 2 else None


def read_keys(action):
    """(path, prop, [(seconds, value text)], loop word or None) of `start(keys(path.prop, [key(t, v), ...], loop:, ease: linear))`."""
    start = call_args(action, 'start')
    keys = call_args(start[0], 'keys') if start and len(start) == 1 else None
    if not keys or len(keys) < 2 or not (keys[1].startswith('[') and keys[1].endswith(']')):
        return None
    m = re.fullmatch(r'((?:\w+\.)*\w+)\.(\w+)', keys[0])
    listed = split_top(keys[1][1:-1])
    if not m or listed is None:
        return None
    points = []
    for item in listed:
        kv = call_args(item, 'key')
        sec = SECONDS.fullmatch(kv[0]) if kv and len(kv) == 2 else None
        if not sec:
            return None                                                 # world(...) and real(...) clocks stay
        points.append((Fraction(sec.group(1) or sec.group(2)), kv[1]))
    opts = {}
    for o in keys[2:]:
        om = re.fullmatch(r'(loop|ease)\s*:\s*(\w+)', o)
        if not om:
            return None
        opts[om.group(1)] = om.group(2)
    if opts.get('loop') not in (None, 'once', 'loop', 'pingpong') or opts.get('ease') not in (None, 'linear'):
        return None
    times = [p[0] for p in points]
    if times[0] != 0 or any(b <= a for a, b in zip(times, times[1:])):
        return None
    return m.group(1), m.group(2), points, opts.get('loop')


def curve_text(points, unit, loop):
    """`curve(0 s: 0 m, ...)`, linear between the points as the old keys are, repeating as loop says."""
    items = ['%s s: %s %s' % (num(t), num(v), unit) for t, v in points]
    if loop == 'loop':
        items.append('repeat: forever')
    if loop == 'pingpong':
        items += ['repeat: forever', 'direction: alternate']
    return 'curve(%s)' % ', '.join(items + ['ease: linear'])


def add_to_at(part, axis, name):
    """Add `name` (metres) to the part's at: along the axis, giving it an at: if it has none. False if at: is not (x, y, z)."""
    at = part.settings().get('at')
    items = ['0', '0', '0'] if at is None else tuple_items(text_of(part.toks[at[0]:at[1] + 1]))
    if items is None or len(items) != 3:
        return False
    items[axis] = name if items[axis] == '0' else '%s + %s' % (items[axis], name)
    text = '(%s)' % ', '.join(items)
    if at is None:
        part.append_item('at: ' + text)
    else:
        part.replace(at[0], at[1], text)
    return True


def rotation_keys(part, trigger, points, loop):
    """What rotation keys become: (the part's rotation: value, the lines for its block), or a reason (a text) to leave them."""
    if trigger != 'created' or loop not in ('loop', 'pingpong'):
        return 'turning keys that are not a loop from the start'
    if any(k in part.settings() for k in TURN_SETTINGS):
        return 'the part has a rotation of its own'
    got = [TURN_KEY.fullmatch(v) for _, v in points]
    if not all(got) or len({m.group(2) for m in got}) != 1:
        return 'keys that are not rotation(a deg) with one about:'
    angles = [Fraction(m.group(1)) for m in got]
    about = ', about: ' + got[0].group(2) if got[0].group(2) else ''
    if loop == 'loop' and angles[0] == 0 and angles[-1] != 0 and angles[-1] % 360 == 0:
        rates = {(b - a) / (t - s) for (s, _), (t, _), a, b in zip(points, points[1:], angles, angles[1:])}
        if len(rates) == 1:
            try:
                return 'rotation(now(world) * %s deg/s%s)' % (num(rates.pop()), about), []
            except ValueError:
                pass                                                    # no exact decimal: a curve instead
    if any(abs(b - a) >= 180 for a, b in zip(angles, angles[1:])):
        return 'two keys half a turn or more apart, which a curve of angles would turn the other way'
    if declares(part, 'spin') or declares(part, 'spinCurve'):
        return 'the part already has a spin'
    curve = curve_text([(t, a) for (t, _), a in zip(points, angles)], 'deg', loop)
    return 'rotation(spin%s)' % about, ['let spinCurve: curve = %s;' % curve, 'calc spin: angle = spinCurve(now(world));']


def offset_keys(part, trigger, own, points, loop):
    """What offset keys along one axis become: ((axis, name), the lines for the part's block), or a reason (a text) to leave them.
    own: the click that starts them is on the part itself."""
    if 'offset' in part.settings():
        return 'the part has an offset of its own'
    values = []
    for _, v in points:
        items = tuple_items(v)
        got = [LENGTH.fullmatch(x) for x in items] if items and len(items) == 3 else [None]
        if not all(got):
            return 'keys that are not plain places'
        values.append([Fraction(m.group(1)) * METRES[m.group(2)] for m in got])
    moving = [a for a in range(3) if any(v[a] for v in values)]
    if len(moving) != 1:
        return 'an offset along more than one axis (or none): no calc of a place, and no spelling for adding places'
    axis = moving[0]
    pts = [(t, v[axis]) for (t, _), v in zip(points, values)]
    once = trigger == 'clicked' and loop in (None, 'once') and own and pts[0][1] == 0 and pts[-1][1] == 0
    if not once and not (trigger == 'created' and loop in ('loop', 'pingpong')):
        return 'neither a loop from the start nor a click on the part that begins and ends where the part is'
    name = 'hop' if once else 'drift'
    if declares(part, name) or declares(part, name + 'Curve') or (once and declares(part, 'hoppedAt')):
        return 'the part already has a %s' % name
    lines = ['var hoppedAt: time = never;'] if once else []
    lines.append('let %sCurve: curve = %s;' % (name, curve_text(pts, 'm', None if once else loop)))
    lines.append('calc %s: length = %sCurve(%s);' % (name, name, 'since(hoppedAt)' if once else 'now(world)'))
    if once:
        lines.append('on clicked() { hoppedAt = now(); }')
    return (axis, name), lines


def guide2_keys(doc):
    """`on(created|clicked(P), start(keys(X.prop, [key(sim(t), v), ...])))` becomes formulas of the clock on the part X: a spin,
    a curve over now(world) for a looping motion, or `hoppedAt` and a curve since it for a one-off on a click."""
    for t in doc.live():
        event = event_of(t)
        if not event or not re.match(r'start\(\s*keys\b', event[1]):
            continue
        got = read_keys(event[1])
        click = call_args(event[0], 'clicked')
        if not got or in_each(t) or not (event[0] == 'created' or (click and len(click) == 1)):
            doc.note(t, 'keys(...) animator in a loop, or with a trigger, options or keys with no clean new form, left')
            continue
        path, prop, points, loop = got
        part = find_part(doc, path)
        last = path.split('.')[-1]

        def uses(name):                                                  # how often the code writes `name.prop`
            return sum(len(re.findall(r'(?<![\w.])%s\.%s\b' % (re.escape(name), prop), code_toks(u))) for u in doc.live())
        if part is None or uses(path) != 1 or (last != path and uses(last)):
            doc.note(t, 'keys(%s.%s): not one part of this file that nothing else names, left' % (path, prop))
            continue
        trigger = 'created' if event[0] == 'created' else 'clicked'
        if prop == 'rotation':
            result = rotation_keys(part, trigger, points, loop)
        elif prop == 'offset':
            result = offset_keys(part, trigger, bool(click) and find_part(doc, click[0]) is part, points, loop)
        else:
            result = 'keys of %s have no clean new form' % prop
        if isinstance(result, str):
            doc.note(t, 'keys(%s.%s) left: %s' % (path, prop, result))
            continue
        first, lines = result
        if prop == 'rotation':
            part.append_item('rotation: ' + first)
        elif not add_to_at(part, *first):
            doc.note(t, 'keys(%s.%s) left: the part\'s at: is not (x, y, z)' % (path, prop))
            continue
        made = add_lines(doc, part, lines) if lines else []
        delete_thing(doc, t, made[0] if made else part)


def guide2_on(doc):
    """`on(clicked(P), set(a, b))` (one set, or a list of them) becomes `on clicked() { a = b; }` in P's block."""
    for t in doc.live():
        event = event_of(t)
        if not event:
            continue
        click = call_args(event[0], 'clicked')
        action = event[1]
        acts = split_top(action[1:-1]) if action.startswith('[') and action.endswith(']') else [action]
        sets = [call_args(a, 'set') for a in acts or []]
        part = find_part(doc, click[0]) if click and len(click) == 1 else None
        if part is None or in_each(t) or not sets or not all(s and len(s) == 2 for s in sets) \
                or re.search(r'\bself\b', action) or any(declares(part, re.split(r'\W', s[0])[0]) for s in sets):
            continue                                                    # listed by guide2_listed
        made = add_lines(doc, part, ['on clicked() { %s }' % ' '.join('%s = %s;' % (a, b) for a, b in sets)])
        delete_thing(doc, t, made[0])


def guide2_sim(doc):
    """`sim(4 s)` is `4 s`: sim is the default clock. world(...) and real(...) stay."""
    for t in doc.live():
        for _, i, j, m in reversed(find_calls(t, {'sim'})):
            inner = text_of(t.toks[j + 1:m]).strip()
            if re.fullmatch(r'%s\s*[a-z]+' % NUMBER, inner):
                t.replace(i, m, inner)
            else:
                doc.note(t, 'sim(%s): not a plain time, left' % inner)


def guide2_listed(doc):
    """What the rules above left: every other `on(...)`, every transition(...) (the old glide eases in and out and no agreed
    spelling says so, and the real ones move whatever part a var holds) and every `offset` still written."""
    for t in doc.live():
        if t.word == 'on' and event_of(t) and not re.match(r'start\(\s*keys\b', event_of(t)[1]):
            doc.note(t, 'on(%s, ...) left: not a click that only sets values, on one named part of this file' % event_of(t)[0])
        if find_calls(t, {'transition'}):
            doc.note(t, 'transition(...) left: no exact approach(...) form')
        if any(x.kind == 'name' and x.text == 'offset' and next_sig(t, i) != '(' for i, x in enumerate(t.toks)):   # not outline.offset(...)
            doc.note(t, 'offset left: not an animated offset a rule can turn into a var')


RULES_GUIDE2 = [guide2_pbr, guide2_derive, guide2_field, guide2_keys, guide2_on, guide2_sim, guide2_listed]


# ---- the text out

def put_ending(thing):
    """The text of a thing with its ending put after its last token of code, before its comment. A comment keeps its column
    where there is room."""
    toks = list(thing.toks)
    if not thing.ending:
        return text_of(toks)
    sig = [i for i, t in enumerate(toks) if not is_blank(t)]
    last = sig[-1]
    # the comment of the last line, and the spaces before it
    rest = toks[last + 1:]
    if rest and rest[0].kind == 'ws' and len(rest) > 1 and rest[1].kind == 'comment':
        width = 2 if thing.ending == '{' else 1
        if len(rest[0].text) >= width + 2:
            rest[0] = Tok('ws', rest[0].text[width:])
    toks[last + 1:] = [Tok('op', ' {' if thing.ending == '{' else thing.ending)] + rest
    return text_of(toks)


def render(doc):
    out = []
    stack = []                    # the things whose '}' is still to write

    def close_until(indent, lead):
        """Close the things at that indentation or deeper; their comment lines that are indented deeper than them are theirs."""
        while stack and stack[-1].indent >= indent:
            h = stack.pop()
            if h.word == 'each':
                continue
            while lead and lead[0].strip().startswith('//') and len(lead[0]) - len(lead[0].lstrip(' ')) > h.indent:
                out.append(lead.pop(0))
            out.append(' ' * h.indent + '}')

    for t in doc.things:
        lead = list(t.lead)
        if t.word != '}':
            close_until(t.indent, lead)
        else:                 # a loop's own '}': the things in its body end first, then the loop
            close_until(t.indent + 1, lead)
            if stack and stack[-1].word == 'each':
                stack.pop()
        out.extend(lead)
        out.append(put_ending(t))
        if t.ending == '{' or t.word == 'each':
            stack.append(t)
    lead = list(doc.tail)
    close_until(0, lead)
    out.extend(lead)
    return '\n'.join(out) + '\n'


# ---- rule 11 (W716): `waypoint` for `arrival`, and no `arrivals` folder. It works on the whole file's tokens, not on Things:
# the folder is often written on one line.

PLACE_WORDS = ('arrival', 'waypoint')


class LeftAlone(Exception):
    """The file cannot be converted without changing what it says."""


def significant(toks):
    return [i for i, t in enumerate(toks) if not is_blank(t)]


def closing_brace(toks, sig, k):
    """The index in sig of the '}' closing the '{' at sig[k], or None."""
    depth = 0
    for j in range(k, len(sig)):
        t = toks[sig[j]]
        if t.kind == 'op' and t.text == '{':
            depth += 1
        elif t.kind == 'op' and t.text == '}':
            depth -= 1
            if depth == 0:
                return j
    return None


def starts_statement(toks, sig, k):
    return k == 0 or toks[sig[k - 1]].text in ('{', '}', ';')


def statements(toks, sig, first, last):
    """The sig indices (start, end) of each statement among sig[first:last]: it ends at its ';', or at the '}' of its block."""
    out = []
    depth = 0
    start = first
    for j in range(first, last):
        t = toks[sig[j]]
        if t.kind == 'op' and t.text in '([{':
            depth += 1
        elif t.kind == 'op' and t.text in ')]}':
            depth -= 1
        if depth == 0 and t.text in (';', '}'):
            out.append((start, j))
            start = j + 1
    if start < last:
        out.append((start, last - 1))
    return out


def brought_name(toks, sig, k):
    """The name the statement beginning at sig[k] gives what it writes: the word after its first, or for an unnamed
    `import "PATH"` the file's name without its ending, as the parser names it."""
    if k + 1 >= len(sig):
        return None
    t = toks[sig[k + 1]]
    if toks[sig[k]].text == 'import' and t.kind == 'str':
        stem = re.split(r'[/\\]', re.split(r'[?#]', t.text[1:-1])[0])[-1]
        dot = stem.rfind('.')
        return stem[:dot] if dot > 0 else stem
    return t.text if t.kind == 'name' else None


def arrivals_folders(toks):
    """The `folder arrivals {` that stand directly in the world (or at the top of an imported file): (sig index of
    'folder', of its '}'), and the names of everything else that stands there."""
    sig = significant(toks)
    has_world = bool(sig) and toks[sig[0]].text == 'world'
    home = 1 if has_world else 0
    folders = []
    others = []
    depth = 0
    k = 0
    while k < len(sig):
        t = toks[sig[k]]
        if t.kind == 'op' and t.text in '([{':
            depth += 1
        elif t.kind == 'op' and t.text in ')]}':
            depth -= 1
        elif t.kind == 'name' and depth == home and starts_statement(toks, sig, k) \
                and brought_name(toks, sig, k) is not None:
            if t.text == 'folder' and toks[sig[k + 1]].text == 'arrivals' and k + 2 < len(sig) and toks[sig[k + 2]].text == '{':
                end = closing_brace(toks, sig, k + 2)
                if end is None:
                    raise LeftAlone("'folder arrivals' is never closed")
                folders.append((k, end))
                k = end + 1
                continue
            others.append(brought_name(toks, sig, k))
        k += 1
    return sig, folders, others


def rename_words(toks):
    """`arrival NAME` at the start of a statement, and the label `arrival:` of a portal(...)."""
    sig = significant(toks)
    calls = []                      # for each bracket open, the name before it
    for k, i in enumerate(sig):
        t = toks[i]
        after = toks[sig[k + 1]] if k + 1 < len(sig) else None
        if t.kind == 'op' and t.text in '([{':
            calls.append(toks[sig[k - 1]].text if t.text == '(' and k else '')
        elif t.kind == 'op' and t.text in ')]}':
            if calls:
                calls.pop()
        elif t.kind == 'name' and t.text == 'arrival' and after is not None:
            if after.kind == 'name' and starts_statement(toks, sig, k):
                toks[i] = Tok('name', 'waypoint')
            elif after.text == ':' and calls and calls[-1] == 'portal' and toks[sig[k - 1]].text == ',':
                toks[i] = Tok('name', 'waypoint')


def without_folder(toks, sig, first, last):
    """The file's text with the folder from sig[first] to its '}' at sig[last] gone, its lines where it stood."""
    open_brace = sig[first + 2]
    close_brace = sig[last]
    for start, end in statements(toks, sig, first + 3, last):
        if toks[sig[start]].text not in PLACE_WORDS + ('import',) or any(toks[sig[j]].text in ('{', '}') for j in range(start, end + 1)):
            raise LeftAlone("'folder arrivals' holds something other than waypoints")
    before = text_of(toks[:sig[first]])
    inner = text_of(toks[open_brace + 1:close_brace])
    after = text_of(toks[close_brace + 1:])
    line = before[before.rfind('\n') + 1:]
    if line.strip():                                        # something stands before it on its line
        return before + inner.strip() + after
    indent = line
    before = before[:len(before) - len(indent)]
    body = inner.split('\n')
    comment = ''
    if body[0].lstrip().startswith('//'):                   # the folder's own line's comment
        comment = body.pop(0).strip()
    head = body.pop(0).strip() if body else ''              # code on the folder's own line
    tail, _, rest = after.partition('\n')
    out = [indent + comment] if comment else []

    def one_a_line(text):
        parts = tokenize(text)
        s = significant(parts)
        if not s:
            return [indent + text.strip()] if text.strip() else []
        lines = []
        done = 0
        for start, end in statements(parts, s, 0, len(s)):
            stop = s[end] + 1
            j = stop
            while j < len(parts) and parts[j].kind in ('ws', 'comment'):
                j += 1
            lines.append(indent + text_of(parts[done:j]).strip())
            done = j
        return lines

    if head:
        out += one_a_line(head)
    if body and not body[-1].strip():
        body.pop()
    depths = [len(x) - len(x.lstrip(' ')) for x in body if x.strip()]
    extra = max(0, min(depths) - len(indent)) if depths else 0
    out += [x[extra:] if x[:extra].strip() == '' else x for x in body]
    if tail.strip():
        out.append(indent + tail.strip())
    text = ''.join(x + '\n' for x in out)
    return before + text + rest


def waypoints(text):
    """Rule 11. Raises LeftAlone."""
    toks = tokenize(text)
    sig, folders, others = arrivals_folders(toks)
    if folders:
        names = []
        for first, last in folders:
            names += [brought_name(toks, sig, a) for a, b in statements(toks, sig, first + 3, last) if a < b]
        clash = sorted((set(names) & set(others)) - {None})
        if clash:
            raise LeftAlone("a waypoint's name is also the name of something else in the world: %s" % ', '.join(clash))
    rename_words(toks)
    text = text_of(toks)
    while True:
        toks = tokenize(text)
        sig, folders, _ = arrivals_folders(toks)
        if not folders:
            return text
        text = without_folder(toks, sig, *folders[0])


def convert(text, name='', state=None, guide2=False, only_waypoints=False):
    """The text of a world in the new form, and the notes (what was left unconverted). guide2 runs RULES_GUIDE2 after."""
    state = name.endswith('.state.ddd') if state is None else state
    notes = []
    original = text
    try:
        text = waypoints(text)       # first, for a file in the new form: the older rules would add a ';' after a folder on one line
    except LeftAlone as why:
        return original, ['left alone: %s' % why]
    if only_waypoints:
        if re.search(r'(?m)^[ \t]*part arrivals\b', text):
            return original, ['left alone: in the old indented form: run without --waypoints']
        return text, notes
    for rules in (RULES, RULES_GUIDE2) if guide2 else (RULES,):
        doc = Doc(text, name, state)
        doc.link()
        for rule in rules:
            rule(doc)
        text = render(doc)
        notes += doc.notes
    try:
        text = waypoints(text)       # again, for a file the rules above have just brought to the new form
    except LeftAlone as why:
        return original, ['left alone: %s' % why]
    return text, notes


def worlds(root):
    out = subprocess.check_output(['git', 'ls-files', '*.ddd'], cwd=root, text=True).split('\n')
    return [root / f for f in out if f]


def under(folder):
    """Every .ddd under the folder, tracked by git or not, leaving out .git."""
    return sorted(p for p in Path(folder).rglob('*.ddd') if '.git' not in p.relative_to(folder).parts and p.is_file())


def main(argv):
    args = argv[1:]
    to_stdout = '--stdout' in args
    check = '--check' in args
    guide2 = '--guide2' in args
    only_waypoints = '--waypoints' in args
    args = [a for a in args if a not in ('--stdout', '--check', '--guide2', '--waypoints')]
    if '--folder' in args:
        k = args.index('--folder')
        if k + 1 >= len(args) or not Path(args[k + 1]).is_dir():
            print('--folder needs a folder', file=sys.stderr)
            return 2
        args[k:k + 2] = [str(p) for p in under(args[k + 1])]
        print('%d world file(s) found' % len(args))
        if not args:
            return 0
    if '--all' in args:
        args = [str(p) for p in worlds(REPO)] + [a for a in args if a != '--all']
    if not args:
        print(__doc__)
        return 2
    changed = 0
    left = []
    for f in args:
        path = Path(f)
        data = path.read_bytes().decode('utf-8')
        end = '\r\n' if '\r\n' in data else '\n'              # a file keeps its line endings
        old = data.replace('\r\n', '\n')
        new, notes = convert(old, path.name, guide2=guide2, only_waypoints=only_waypoints)
        for n in notes:
            print('%s: %s' % (f, n), file=sys.stderr)
        if any(n.startswith('left alone:') for n in notes):
            left.append(f)
        if to_stdout:
            sys.stdout.write(new)
        elif new != old:
            changed += 1
            if not check:
                path.write_bytes(new.replace('\n', end).encode('utf-8'))
    if not to_stdout:
        print('%d file(s) %s, %d left alone' % (changed, 'would change' if check else 'changed', len(left)))
        for f in left:
            print('left alone: %s' % f)
    return 1 if left or (check and changed) else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv))

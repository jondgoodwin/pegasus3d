#!/usr/bin/env python3
"""W514: convert a world from the old written form (indented lines) to the form of Guide 1 (braces and semicolons, kind words).

usage: convert-world.py FILE.ddd ...          rewrite each file in place; print what was left unconverted, one line each
       convert-world.py --stdout FILE.ddd     print the converted text instead
       convert-world.py --all                 every .ddd world of the repository (git ls-files), in place
       convert-world.py --check FILE.ddd ...  change nothing; exit 1 if a file would change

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
MATERIAL_FALLBACK = {'physical', 'plain', 'matte', 'water', 'reflective', 'translucent', 'clearCoat', 'glowing'}
NOT_SOLID_MATERIALS = ('glow', 'water', 'pondWater', 'sea', 'sky')      # rule 0: the materials of what is not solid
NOT_SOLID_SHAPES = ('islandSea', 'water')                                # rule 0: and the shapes of it
KIND_WORDS = {'world', 'part', 'folder', 'material', 'light', 'arrival', 'player'}   # the words a thing that holds others may begin with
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


def convert(text, name='', state=None):
    """The text of a world in the new form, and the notes (what was left unconverted)."""
    doc = Doc(text, name, name.endswith('.state.ddd') if state is None else state)
    doc.link()
    for rule in RULES:
        rule(doc)
    return render(doc), doc.notes


def worlds(root):
    out = subprocess.check_output(['git', 'ls-files', '*.ddd'], cwd=root, text=True).split('\n')
    return [root / f for f in out if f]


def main(argv):
    args = argv[1:]
    to_stdout = '--stdout' in args
    check = '--check' in args
    args = [a for a in args if a not in ('--stdout', '--check')]
    if '--all' in args:
        args = [str(p) for p in worlds(REPO)] + [a for a in args if a != '--all']
    if not args:
        print(__doc__)
        return 2
    changed = 0
    for f in args:
        path = Path(f)
        old = path.read_text(encoding='utf-8')
        new, notes = convert(old, path.name)
        for n in notes:
            print(n, file=sys.stderr)
        if to_stdout:
            sys.stdout.write(new)
        elif new != old:
            changed += 1
            if not check:
                path.write_text(new, encoding='utf-8', newline='\n')
    if check and changed:
        print('%d file(s) would change' % changed)
        return 1
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv))

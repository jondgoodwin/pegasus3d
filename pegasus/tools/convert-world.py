#!/usr/bin/env python3
"""W514: convert a world from the old written form (indented lines) to the form of Guide 1 (braces and semicolons, kind words).

usage: convert-world.py FILE.ddd ...          rewrite each file in place; print what was left unconverted, one line each
       convert-world.py --stdout FILE.ddd     print the converted text instead
       convert-world.py --all                 every .ddd world of the repository (git ls-files), in place
       convert-world.py --check FILE.ddd ...  change nothing; exit 1 if a file would change

The language's written form keeps changing while Jon goes through it. A change to the form is made HERE (a new rule, or an
edit to one), then this is run over every world: worlds are never edited by hand for it. The rule is the manual's page for the form;
each is one function below, called in the order of RULES. Run again over a converted file and nothing changes (every rule
leaves alone what is already in the new form).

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


# ---- things: the logical lines of a file

class Thing:
    def __init__(self, lead, indent, lines, number):
        self.lead = lead                  # the blank and comment-only lines before it, as written
        self.indent = indent
        self.number = number              # the line it begins on, from 1
        self.toks = tokenize('\n'.join(lines))
        self.parent = None
        self.children = []
        self.word = self.first_word()     # what it begins with: 'part', 'fn', 'each', 'on', '}' ...
        self.ending = ''                  # what rule 1 puts at its end: '{', ';' or nothing
        self.deleted = False

    def first_word(self):
        sig = self.sig()
        if not sig:
            return ''
        t = self.toks[sig[0]]
        return t.text

    def sig(self):
        """The indices of the tokens that are not spaces, line ends or comments."""
        return [i for i, t in enumerate(self.toks) if not is_blank(t)]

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
                for c in re.sub(r'"[^"]*"', '""', body):
                    if c in '([{':
                        depth += 1
                    elif c in ')]}':
                        depth -= 1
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


def holds_card_portal(t):
    """Whether the part t has a `portal(self, ..., as: card, ...)` inside it."""
    for child in t.children:
        code = child.code().replace(' ', '')       # the tokens of a thing, without its spaces
        if not child.deleted and code.startswith('portal(') and 'as:card' in code:
            return True
    return False


def rule_4_box(doc):
    """`box(x: a ..= b, y: c ..= d, z: e ..= f)` is `box(width: b-a, height: d-c, depth: f-e)`, and the box's bottom centre
    ((a+b)/2, c, (e+f)/2) is added to the part's `at:`. Only where every number is plain and nothing turns the part; else the
    box stays as it was, and is noted."""
    for t in doc.live():
        if t.word not in ('part', 'material', 'light') or t.call_name() != 'box':
            continue
        v = t.value()
        text = text_of(t.toks[v[0]:v[1] + 1])
        m = BOX.fullmatch(text)
        if not m:
            if 'x:' in text and '..=' in text:
                doc.note(t, 'box(x: ..) with numbers that are not plain, left in the old form')
            continue
        a, b, c, d, e, f = (Fraction(m.group(i).replace(' ', '')) for i in range(1, 7))
        settings = t.settings()
        turned = FRAME_SETTINGS & set(settings)
        if turned:
            doc.note(t, 'box(x: ..) on a part with %s, left in the old form' % ', '.join(sorted(turned)))
            continue
        if holds_card_portal(t):
            doc.note(t, 'box(x: ..) on a portal card, left in the old form: the browser takes the part\'s origin as the middle of the '
                        'card\'s face (pegasuscore/src/simactor.cone announceCards), and the new box stands on it')
            continue
        centre = ((a + b) / 2, c, (e + f) / 2)
        if 'at' in settings:
            s = settings['at']
            old = AT.fullmatch(text_of(t.toks[s[0]:s[1] + 1]))
            if not old:
                doc.note(t, 'box(x: ..) with an at: that is not three plain numbers, left in the old form')
                continue
            at = tuple(Fraction(old.group(i).replace(' ', '')) + centre[i - 1] for i in (1, 2, 3))
            t.replace(s[0], s[1], vec(at))
        elif centre != (0, 0, 0):
            t.append_item('at: ' + vec(centre))
        t.replace(v[0], v[1], 'box(width: %s, height: %s, depth: %s)' % (num(b - a), num(d - c), num(f - e)))


NUM = r'(-?\s*\d+(?:\.\d+)?)'
BOX = re.compile(r'box\(\s*x:\s*%s\s*\.\.=\s*%s\s*,\s*y:\s*%s\s*\.\.=\s*%s\s*,\s*z:\s*%s\s*\.\.=\s*%s\s*\)' % ((NUM,) * 6))
AT = re.compile(r'\(\s*%s\s*,\s*%s\s*,\s*%s\s*\)' % ((NUM,) * 3))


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
        if t.word in ('}', 'fn', 'each'):
            continue
        t.ending = '{' if t.children else ';'
        if t.children and not opens_block(t):
            doc.note(t, 'holds others, but what ends its line cannot be followed by a brace')
            t.ending = ';'
    # a part header may not carry a brace at its top level (an `if` value): put the value in parentheses
    for t in doc.live():
        if t.word in ('part', 'world', 'folder', 'material', 'light', 'arrival', 'player'):
            wrap_if(t)


def opens_block(thing):
    """Can a '{' follow the last token of the line? (The reader takes it for a block after a name, number, text, ')' or ']'.)"""
    last = thing.toks[thing.sig()[-1]]
    return last.kind in ('name', 'num', 'str') or last.text in (')', ']')


def wrap_if(thing):
    """`material: if a { b } else { c }` is read by the new form's reader as a block at the '{': put it in parentheses."""
    for key, (a, b) in thing.settings().items():
        if thing.toks[a].text == 'if' and thing.toks[b].text == '}':
            thing.toks[a:b + 1] = [Tok('op', '(')] + thing.toks[a:b + 1] + [Tok('op', ')')]
            return


RULES = [rule_5_solid, rule_4_box, rule_0_not_solid, rule_3_matte, rule_2_kind_words, rule_1_blocks]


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
    if looks_new(text):
        return text, []
    doc = Doc(text, name, name.endswith('.state.ddd') if state is None else state)
    doc.link()
    for rule in RULES:
        rule(doc)
    return render(doc), doc.notes


def looks_new(text):
    """Is the file already in the new form (its first line of code begins `world` and ends with '{')? It is left as it is."""
    for line in text.split('\n'):
        code = code_of(line).strip()
        if code:
            return code.startswith('world ') and code.endswith('{')
    return False


# Worlds that stay in the old form, each with its reason: they are made of mistakes, to show what the reader says about the
# old form's mistakes (the lines and columns of tools\checkworlds-expected\NAME.txt), so a converted copy would test something else.
LEAVE_OLD = {
    'guidebrowser/worlds/broken.ddd': 'a mistake in every part, to check that each loses only its own part (old form)',
    'guidebrowser/worlds/misbehaved.ddd': 'mistakes in behaviours, checked by line and column (old form)',
    'guidebrowser/worlds/unchecked.ddd': 'mistakes the checker finds, checked by line and column (old form)',
    'pegasus/worlds/halfbroken.ddd': 'a world that half loads: its mistakes are checked by line and column (old form)',
}


def worlds(root):
    out = subprocess.check_output(['git', 'ls-files', '*.ddd'], cwd=root, text=True).split('\n')
    return [root / f for f in out if f and f not in LEAVE_OLD]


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

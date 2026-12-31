"""Split a world's .ddd into many files and a manifest (see src/worldfetch.cone: a manifest ends in .world and has one line a
file, "NAME SIZE HASH PATH"; the world's text is the files' texts one after the other).

    python splitworld.py WORLD.ddd OUT_DIR NAME [--max-indent N] [--pad BYTES]

Each file starts at a line whose indent is at most --max-indent (default 2: the root's children) and that begins a part or the
like, so a file is a run of whole declarations; the concatenation is the original text exactly. It cuts both written forms: the
old by indentation alone, the new (Guide 1) the same way, since each thing's closing `}` is on a line of its own at the thing's
own indent and stays with the chunk of the thing it closes. --pad adds that many bytes of
comment lines to the end of each file (a world whose files are bigger than first.ddd's few hundred bytes: the text is the same
world, the files are heavier, so a slow link has something to carry).

The manifest line of a file: NAME; SIZE, its bytes; HASH, the SHA-256 of the file as 64 lower-case hex digits (the
Loader's `contentHash`); PATH, the dotted path of the part declared on the file's first line, or when the file starts with
something else (a field, an each, an on), of the part that line sits in. After them, a line with PATH "-" for every file
the world uses (`worldUses`), copied from beside WORLD.ddd.
"""
import hashlib
import os
import re
import sys


def content_hash(data):
    """worldfetch.cone / meshcache.cone `contentHash`: SHA-256, 64 lower-case hex digits (W156; it was a 64-bit sum)."""
    return hashlib.sha256(data).hexdigest()


# the words that declare a thing with a name: the old form's `part`, `template` (W637) and the new form's kinds (Guide 1)
PART_KINDS = ("part", "template", "folder", "material", "light", "waypoint", "arrival")


def part_name(stripped):
    """The name after the kind word ('part lawn: physical(...)' and 'material lawn: matte(...);' are lawn), or None if the
    line does not declare a named part (the new form's `world` and `player` lines have none)."""
    kind = stripped.split(" ")[0]
    if kind not in PART_KINDS:
        return None
    rest = stripped[len(kind) + 1:]
    end = 0
    while end < len(rest) and (rest[end].isalnum() or rest[end] == "_"):
        end += 1
    return rest[:end] or None


def main():
    args = sys.argv[1:]
    maxIndent = 2
    pad = 0
    while "--max-indent" in args:
        i = args.index("--max-indent"); maxIndent = int(args[i + 1]); del args[i:i + 2]
    while "--pad" in args:
        i = args.index("--pad"); pad = int(args[i + 1]); del args[i:i + 2]
    src, out, name = args
    lines = open(src, encoding="utf-8").read().split("\n")
    if lines and lines[-1] == "":
        lines.pop()
    chunks = [[]]
    paths = [None]
    stack = []  # (indent, part name) of the parts open at the current line
    for line in lines:
        stripped = line.lstrip(" ")
        indent = len(line) - len(stripped)
        starts = stripped.split("(")[0].split(" ")[0] in PART_KINDS + ("world", "player", "worldAvatars", "fn", "each", "on", "solid", "field")
        code = bool(stripped) and not stripped.startswith("//")
        if code:
            while stack and stack[-1][0] >= indent:
                stack.pop()
        pname = part_name(stripped) if code else None
        if chunks[-1] and code and indent <= maxIndent and starts:
            chunks.append([])
            paths.append(None)
        if paths[-1] is None and code:
            paths[-1] = ".".join([n for _, n in stack] + ([pname] if pname else []))
        chunks[-1].append(line)
        if pname:
            stack.append((indent, pname))
    os.makedirs(out, exist_ok=True)
    entries = []
    for n, chunk in enumerate(chunks):
        text = "\n".join(chunk) + "\n"
        if pad:
            filler = "// padding to make the file heavier: " + "x" * 60 + "\n"
            while len(text.encode("utf-8")) < len("\n".join(chunk).encode("utf-8")) + pad:
                text += filler
        fname = "%s-%02d.ddd" % (name, n)
        data = text.encode("utf-8")
        with open(os.path.join(out, fname), "wb") as f:
            f.write(data)
        entries.append("%s %d %s %s" % (fname, len(data), content_hash(data), paths[n] or name))
    # every file the world uses, held (PATH "-"): the Loader refuses one the manifest does not list
    used = used_files(lines)
    for fname in used:
        parts = fname.split("/")
        if (len(fname.split()) != 1 or "\\" in fname or ":" in fname or ".." in parts or "" in parts
                or fname in [e.split(" ")[0] for e in entries]):
            sys.exit("splitworld: '%s' is used by the world and cannot be listed beside its manifest" % fname)
        with open(os.path.join(os.path.dirname(src), fname), "rb") as f:
            data = f.read()
        os.makedirs(os.path.dirname(os.path.join(out, fname)), exist_ok=True)
        with open(os.path.join(out, fname), "wb") as f:
            f.write(data)
        entries.append("%s %d %s -" % (fname, len(data), content_hash(data)))
    with open(os.path.join(out, name + ".world"), "w", encoding="utf-8", newline="\n") as f:
        f.write("// the files of the world, in order: NAME SIZE HASH PATH\n" + "\n".join(entries) + "\n")
    print("%s: %d files" % (name, len(entries)))


def used_files(lines):
    """The files named by 'worldUses(file: "x.ddd")' on lines that are not comments, each once, in order."""
    out = []
    for line in lines:
        m = re.match(r'\s*worldUses\(\s*file:\s*"([^"]*)"', line)
        if m and m.group(1) not in out:
            out.append(m.group(1))
    return out


main()

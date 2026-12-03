#!/usr/bin/env python3
"""W261: from a knight world (knight5.ddd), write an inspector world: one part per named stage of knightMesh().

Each `let NAME = ...` in knightMesh() whose value is a shape is a stage. The part `s_NAME` is knightMesh()'s body cut
after that statement and answering NAME, so it builds the mesh as it stands there. `s_final` is the whole function.
The Loader builds every part; with PEGASUS_DUMP_POLY set, the builder writes each part's pieces (quads kept) to a file.
Nothing is read from or written to the knight's own files: the source is copied (read only).

usage: make-stages.py SOURCE.ddd OUT.ddd [OUT_STAGES.txt] [FUNCTION]
W299: FUNCTION names the program (default knightMesh; horseMesh, maleMesh, femaleMesh for the gallery subjects).
"""
import re
import sys

NOT_SHAPES = re.compile(r"=\s*(nearestBoundaryVertex|firstBoundaryVertex|vertexCount|facesNear|heightPatch)\(")
ALIAS = re.compile(r"=\s*[A-Za-z_]\w*;\s*$")


def main():
    src, out = sys.argv[1], sys.argv[2]
    stages_out = sys.argv[3] if len(sys.argv) > 3 else None
    fn = sys.argv[4] if len(sys.argv) > 4 else "knightMesh"
    lines = open(src, encoding="utf-8").read().split("\n")
    start = next(i for i, l in enumerate(lines) if l.startswith("    fn %s() shape {" % fn))
    end = next(i for i in range(start + 1, len(lines)) if lines[i] == "    }")
    body = lines[start + 1:end]
    # statements start at exactly 6 spaces of indent (comments included); everything else continues the one before
    stmts = []
    for l in body:
        if re.match(r"^      \S", l) or re.match(r"^ {7,}(let|var) \w+ =", l):
            stmts.append([l])
        elif stmts:
            stmts[-1].append(l)
    stages = []          # (name, index of its statement)
    for i, s in enumerate(stmts):
        first = s[0]
        m = re.match(r"^\s+(let|var) (\w+) =", first)
        if not m:
            continue
        name = m.group(2)
        text = "\n".join(s)
        if NOT_SHAPES.search(text) or ALIAS.search(text.split("\n")[-1]) and len(s) == 1:
            continue
        if name == "whole":
            continue          # `var whole` is rebound by the nostril loop: its stages are browed and the final
        stages.append((name, i))
    prelude = lines[:start]            # everything up to knightMesh: the header, materials, helpers
    # the world's tail after the knight part: drop the knight's `part head`, the sun and arrivals are kept
    tail = lines[end + 1:]
    tail = [l for l in tail if not re.match(r"    part \w+: %s\(\)" % fn, l)]
    o = []
    o.extend(prelude)
    for name, i in stages:
        o.append("    fn stage_%s() shape {" % name)
        for s in stmts[:i + 1]:
            o.extend(s)
        o.append("      %s" % name)
        o.append("    }")
    o.append("    fn stage_final() shape {")
    o.extend(body)
    o.append("    }")
    # W299: the world's first material (boxwood for the knight and the horse, skin for the people)
    mat = next((re.match(r"    part (\w+): \[", l).group(1) for l in prelude if re.match(r"    part (\w+): \[", l)), "boxwood")
    for name, i in stages:
        o.append("    part s_%s: stage_%s(), material: materials.%s" % (name, name, mat))
    o.append("    part s_final: stage_final(), material: materials.%s" % mat)
    o.extend(tail)
    open(out, "w", encoding="utf-8", newline="\n").write("\n".join(o))
    names = [n for n, _ in stages] + ["final"]
    if stages_out:
        open(stages_out, "w", encoding="utf-8", newline="\n").write("\n".join(names) + "\n")
    print("stages:", len(names), " ".join(names))


main()

# Writes world field values into a store the server has just made (W311, for store-upgrade-test.ps1: only a click can set a
# world field, and the test has no client). A part field is written as the server writes it, the target part's schema number.
#   python store-seed.py FILE NAME:POSITION=VALUE ...      VALUE is a number, or @part.path
# Under the checks' mutants the field is what the mutant server would have written: named f<POSITION> (store-by-position),
# or a number holding the target's slot (store-part-slot).
import sqlite3, struct, sys

def bits(v):
    return struct.unpack('<q', struct.pack('<d', v))[0]

db = sqlite3.connect(sys.argv[1])
fields = dict((name, (num, type)) for num, name, type in db.execute("select num, name, type from schema where kind = 'field'"))
parts = db.execute("select num, name from schema where kind = 'part' order by num").fetchall()
for arg in sys.argv[2:]:
    key, value = arg.split('=')
    name, position = key.split(':')
    num, type = fields[name] if name in fields else fields['f' + position]
    if value.startswith('@'):
        slot, part = next((i, n) for i, (n, path) in enumerate(parts) if path == value[1:])
        raw = part if type == 'part' else bits(float(slot))
    else:
        raw = bits(float(value))
    db.execute('insert or replace into field (num, value) values (?, ?)', (num, raw))
db.commit()
db.close()

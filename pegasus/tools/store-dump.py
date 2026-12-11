# Prints a world store's rows (W311), for the store tests: python store-dump.py FILE
#   player WHO NAME BITS VALUE (W313) | schema KIND NAME TYPE | field NAME BITS VALUE (a part field: BITS is its part's schema number) | pfield PART NAME WORD BITS VALUE | offset PART X Y Z | retired NAME
import sqlite3, struct, sys

def num(bits):
    return struct.unpack('<d', struct.pack('<q', bits))[0]

db = sqlite3.connect(sys.argv[1])
names = dict((n, name) for n, name in db.execute('select num, name from schema'))
for kind, name, type in db.execute('select kind, name, type from schema order by num'):
    print('schema', kind, name, type)
for n, v in db.execute('select num, value from field order by num'):
    print('field', names[n], v, num(v))
for part, n, k, v in db.execute('select part, num, k, value from pfield order by part, num, k'):
    print('pfield', names[part], names[n], k, v, num(v))
for part, x, y, z in db.execute('select part, x, y, z from "offset" order by part'):
    print('offset', names[part], num(x), num(y), num(z))
for who, n, v in db.execute('select who, num, value from player order by who, num'):
    print('player', who, names[n], v, num(v))
for (name,) in db.execute('select name from retired_schema order by num'):
    print('retired', name)
db.close()

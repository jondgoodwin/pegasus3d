#!/bin/bash
# Runs ON THE BOX, sent by deploy.ps1 (bash -s): builds release into ~/pegasus/deploy/<tree>/ under nice -n 10, then runs --checks
# and the package tests. Arguments: <tree> <cone dir name under ~/pegasus> <what: comma list of server,accounts,worlds>.
# Nothing here touches ~/pegasus/current, ~/pegasus/live, a unit, a key, the SMTP env file or a database.
set -euo pipefail
TREE=$1; CONEDIR=$2; WHAT=$3
P=$HOME/pegasus; T=$P/deploy/$TREE; C=$P/$CONEDIR
export CONGO_HOME=$T/src/tools/congo-home CONEC=$C/build/x64-release/conec CONESTD=$C/build/x64-release/libconestd.a
# Cone's sqlite package links with -lsqlite3. The box has libsqlite3.so.0 but no libsqlite3.so and no -dev package, so a
# directory made here (no install, no root) holds the one link the linker looks for, and goes FIRST on LIBRARY_PATH. The
# sqlitesync lines below stay: accounts still uses sqlitesync (its own libsqlite3.a, found in the second directory).
# This may become unnecessary once Cone row 1659 merges (it may make the package link on Linux without the symlink): the job
# that deletes sqlitesync, or a later cleanup, takes it out then.
mkdir -p "$T/sqlite-link"
ln -sfn /lib/x86_64-linux-gnu/libsqlite3.so.0 "$T/sqlite-link/libsqlite3.so"
export LIBRARY_PATH=$T/sqlite-link:$T/src/sqlitesync/c/out
[ -x "$CONEC" ] || { echo "no compiler at $CONEC"; exit 3; }
CG="nice -n 10 python3 $C/tools/congo/congo.py"
want() { case ",$WHAT," in *",$1,"*) return 0;; esac; return 1; }
cd "$T/src"

if want server || want accounts; then
  echo "== sqlitesync library"
  mkdir -p sqlitesync/c/out
  prev=$(ls -1dt "$P"/deploy/*/src/sqlitesync/c/out/libsqlite3.a 2>/dev/null | grep -v "/$TREE/" | head -1 || true)
  if [ -n "$prev" ] && cmp -s "$(dirname "$prev")/../sqlite3.c" sqlitesync/c/sqlite3.c; then
    cp "$prev" sqlitesync/c/out/libsqlite3.a; echo "reused $prev"
  else
    nice -n 10 gcc -O2 -fPIC -DSQLITE_THREADSAFE=1 -DSQLITE_OMIT_LOAD_EXTENSION -DSQLITE_DQS=0 -c sqlitesync/c/sqlite3.c -o sqlitesync/c/out/sqlite3.o
    ar rcs sqlitesync/c/out/libsqlite3.a sqlitesync/c/out/sqlite3.o
  fi
fi
mkdir -p "$T/bin"
if want server; then
  echo "== pegasusserver"
  (cd pegasusserver && $CG build --release)
  cp pegasusserver/build/release/pegasusserver "$T/bin/pegasusserver"
  "$T/bin/pegasusserver" --checks
fi
if want accounts; then
  echo "== accountservice"
  (cd accountservice && $CG build --release)
  cp accountservice/build/release/accountservice "$T/bin/accountservice"
fi
if want server || want accounts; then
  for pkg in sqlitesync jose noiseprotocol worldstore accounts; do
    echo "== test $pkg"
    (cd $pkg && $CG test) > "$T/test-$pkg.log" 2>&1 || { tail -30 "$T/test-$pkg.log"; echo "TEST FAILED: $pkg"; exit 4; }
    tail -1 "$T/test-$pkg.log"
  done
fi
# Every tree holds both programs, since `current` switches for all units at once: one not rebuilt (not in -What) is carried
# over from the tree `current` points at. A unit restarted later (a crash, a reboot) would otherwise find no program.
for prog in pegasusserver accountservice; do
  if [ ! -x "$T/bin/$prog" ]; then
    cur=$(readlink -f "$P/current" || true)
    if [ -n "$cur" ] && [ -x "$cur/bin/$prog" ]; then cp -p "$cur/bin/$prog" "$T/bin/$prog"; echo "carried $prog over from $cur (not rebuilt)"
    else echo "MISSING: $prog was not built and $P/current has none to carry over"; exit 5; fi
  fi
done
echo "$TREE" > "$T/bin/BUILD_TREE"
echo "== built $TREE"

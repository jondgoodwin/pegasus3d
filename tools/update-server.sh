#!/bin/bash
# Runs ON THE WEB SERVER, sent by tools/update.ps1:   build <pegasus3d commit> <cone commit>   then   install <same> <same>
# One standing folder, ~/pegasus/server: src (a clone, so only what changed is compiled) and bin (what the services run).
# build changes nothing that runs. install stops the services, keeps the old programs (*.before) and a copy of the saved data
# (data.before), puts the new programs in, and starts the services; if one doesn't answer, the old programs go back.
# bin/installed records "<pegasus3d commit> <cone commit>" of what runs; update.ps1 reads it. There is none while the programs
# are being changed. With them, install puts that commit's publish-worlds.sh into ~/pegasus/live/bin.
set -euo pipefail
DO=$1; COMMIT=$2; CONE=$3
P=$HOME/pegasus; S=$P/server; C=$P/cone-${CONE:0:9}
UNITS="pegasus-world-hubserver pegasus-world-chess pegasus-accounts"
PROGRAMS="pegasusserver accountservice"

if [ "$DO" = build ]; then
  mkdir -p "$S/bin"
  # one build here at a time
  exec 9> "$S/lock"; flock -w 600 9 || { echo "another update is still building"; exit 1; }
  if [ "$(cat "$C/MASTER_HASH" 2>/dev/null)" != "$CONE" ]; then
    echo "== building Cone ${CONE:0:9}"
    mkdir -p "$C"; cd "$C"
    git init -q .; git fetch -q --depth 1 https://github.com/jondgoodwin/cone.git "$CONE"; git checkout -q -f FETCH_HEAD
    nice -n 10 cmake -G Ninja -S . -B build/x64-release -DCMAKE_BUILD_TYPE=Release -DLLVM_DIR=/usr/lib/llvm-23/lib/cmake/llvm
    nice -n 10 ninja -C build/x64-release -j2 || nice -n 10 ninja -C build/x64-release -j1
    echo "$CONE" > MASTER_HASH
  fi
  [ -d "$S/src/.git" ] || git clone -q https://github.com/jondgoodwin/pegasus3d.git "$S/src"
  cd "$S/src"; git fetch -q origin; git checkout -q -f --detach "$COMMIT"
  # the machine has libsqlite3.so.0 but not the name the linker looks for
  mkdir -p "$S/sqlite-link"; ln -sfn /lib/x86_64-linux-gnu/libsqlite3.so.0 "$S/sqlite-link/libsqlite3.so"
  export LIBRARY_PATH=$S/sqlite-link CONGO_HOME=$S/src/tools/congo-home
  export CONEC=$C/build/x64-release/conec CONESTD=$C/build/x64-release/libconestd.a
  for prog in $PROGRAMS; do
    echo "== $prog"
    (cd "$prog" && nice -n 10 python3 "$C/tools/congo/congo.py" build --release)
    cp "$prog/build/release/$prog" "$S/bin/$prog.new"
  done
  echo "$COMMIT" > "$S/bin/built"
  exit 0
fi

[ "$DO" = install ] || { echo "build or install, not '$DO'"; exit 2; }
[ "$(cat "$S/bin/built")" = "$COMMIT" ] || { echo "the programs built here are not $COMMIT"; exit 1; }
answers() {   # every service answers within 30 s of $1
  local u code
  for _ in $(seq 15); do
    sleep 2
    code=$(curl -s -o /dev/null -w '%{http_code}' https://web3d.jondgoodwin.com/accounts/ || true)
    [ "$code" = 200 ] || [ "$code" = 404 ] || continue
    for u in pegasus-world-hubserver pegasus-world-chess; do
      # (not grep -q: it stops at the match, and pipefail then counts journalctl's broken pipe as a failure)
      journalctl -u $u --since "$1" --no-pager -o cat | grep Serving > /dev/null || continue 2
    done
    return 0
  done
  return 1
}
# the first time, the programs running now become this folder's old ones
for prog in $PROGRAMS; do [ -e "$S/bin/$prog" ] || cp -p "$P/current/bin/$prog" "$S/bin/$prog"; done
was=$(cat "$S/bin/installed" 2>/dev/null || true)
since=$(date '+%Y-%m-%d %H:%M:%S')
sudo -n systemctl stop $UNITS
rm -rf "$S/data.before"; cp -a "$P/live/data" "$S/data.before"
rm -f "$S/bin/installed"      # a half install then reads as nothing installed
for prog in $PROGRAMS; do mv -f "$S/bin/$prog" "$S/bin/$prog.before"; mv -f "$S/bin/$prog.new" "$S/bin/$prog"; done
rm -f "$S/bin/built"
ln -sfn "$S" "$P/current.new" && mv -T "$P/current.new" "$P/current"
sudo -n systemctl start $UNITS || true
if answers "$since"; then
  # the worlds' publisher comes with the programs, whole or not at all (a rename); before the record, so a failure is tried again
  git -C "$S/src" show "$COMMIT:tools/deploy/remote/publish-worlds.sh" > "$P/live/bin/publish-worlds.sh.new"
  chmod 755 "$P/live/bin/publish-worlds.sh.new"
  mv -f "$P/live/bin/publish-worlds.sh.new" "$P/live/bin/publish-worlds.sh"
  echo "$COMMIT $CONE" > "$S/bin/installed"
  echo "Servers restarted, and all three answer."; exit 0
fi
echo "A service does not answer. Going back to the old programs. What they said:"
for u in $UNITS; do echo "-- $u"; journalctl -u $u --since "$since" --no-pager -o cat | tail -8; done
sudo -n systemctl stop $UNITS || true
for prog in $PROGRAMS; do mv -f "$S/bin/$prog.before" "$S/bin/$prog"; done
since=$(date '+%Y-%m-%d %H:%M:%S')
sudo -n systemctl start $UNITS || true
if answers "$since"; then [ -z "$was" ] || echo "$was" > "$S/bin/installed"; echo "The old programs are back and answer."; else echo "THE OLD PROGRAMS DON'T ANSWER EITHER. Saved data from before: $S/data.before"; fi
exit 1

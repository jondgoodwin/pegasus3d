#!/bin/bash
# Tests of publish-worlds.sh, and of the install step of update-server.sh: a pretend repository and folders in a temporary
# folder, with `systemctl`, `sudo`, `curl` and `journalctl` pretended. Nothing real is published, installed or restarted.
# Needs Linux (git, flock). usage: test-publish-worlds.sh [<publish-worlds.sh> [<update-server.sh>]]      exit 0 if all pass
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
SCRIPT=$(readlink -f "${1:-$here/remote/publish-worlds.sh}")
SERVER=$(readlink -f "${2:-$here/../update-server.sh}")
t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
LIVE=$t/live; WWW=$t/www
fails=0
check() {   # check <name> <condition...>
  local name=$1; shift
  if eval "$*"; then echo "ok   $name"; else echo "FAIL $name"; fails=$((fails + 1)); printf '%s\n' "${out:-}" | tail -6 | sed 's/^/     | /'; fi
}

# ---- the pretend machine
mkdir -p "$t/bin" "$t/dead" "$t/fast"
cat > "$t/bin/sudo" <<'EOF'
#!/bin/sh
[ "$1" = -n ] && shift
exec "$@"
EOF
cat > "$t/bin/systemctl" <<EOF
#!/bin/sh
if [ "\$1" = is-active ]; then for u; do :; done; [ ! -e "$t/dead/\$u" ]; exit; fi
echo "\$*" >> "$t/calls"
[ -z "\${PRETEND_SLEEP:-}" ] || sleep "\$PRETEND_SLEEP"
EOF
cat > "$t/bin/journalctl" <<'EOF'
#!/bin/sh
echo Serving
EOF
cat > "$t/bin/curl" <<'EOF'
#!/bin/sh
if grep -q bad "$HOME/pegasus/server/bin/pegasusserver"; then printf 502; else printf 200; fi
EOF
printf '#!/bin/sh\n' > "$t/fast/sleep"
chmod +x "$t"/bin/* "$t/fast/sleep"
export PATH=$t/bin:$PATH
for c in sudo systemctl journalctl curl; do [ "$(command -v $c)" = "$t/bin/$c" ] || { echo "FAIL $c is not the pretend one: stopped"; exit 1; }; done

# ---- the pretend island-worlds
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.invalid GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.invalid
git init -q --bare -b master "$t/origin.git"
git clone -q "$t/origin.git" "$t/author" 2>/dev/null
A="git -C $t/author"
save() { $A add -A; $A commit -q -m "$1"; $A rev-parse HEAD; }
for w in chess gallery; do
  mkdir -p "$t/author/worlds/$w"
  echo "world $w worldState(file: \"$w.state.ddd\") one" > "$t/author/worlds/$w/$w.ddd"
  echo state > "$t/author/worlds/$w/$w.state.ddd"
done
mkdir -p "$t/author/parts/recreation"; echo part > "$t/author/parts/recreation/a.ddd"; echo shelf > "$t/author/parts/recreation.ddd"
c1=$(save c1)
echo two >> "$t/author/worlds/chess/chess.ddd"; c2=$(save c2)
rm "$t/author/worlds/gallery/gallery.state.ddd"; broken=$(save broken)
echo state > "$t/author/worlds/gallery/gallery.state.ddd"; echo three >> "$t/author/worlds/gallery/gallery.ddd"; c3=$(save c3)
$A push -q origin master
$A checkout -q -b side "$c1"; echo aside >> "$t/author/worlds/chess/chess.ddd"; off=$(save off); $A push -q origin side
mkdir -p "$LIVE" "$WWW"
git clone -q "$t/origin.git" "$LIVE/island-worlds"
sed "s|^LIVE=.*|LIVE=$LIVE|; s|^WWW=.*|WWW=$WWW|" "$SCRIPT" > "$t/publish-worlds.sh"
grep -qx "LIVE=$LIVE" "$t/publish-worlds.sh" && grep -qx "WWW=$WWW" "$t/publish-worlds.sh" || { echo "FAIL the folders could not be pretended: stopped"; exit 1; }

publish() { : > "$t/calls"; out=$(bash "$t/publish-worlds.sh" "$@" 2>&1); code=$?; calls=$(cat "$t/calls"); }
record() { cat "$LIVE/published.commit" 2>/dev/null; }
last() { printf '%s\n' "$out" | tail -1; }
chess() { cat "$LIVE/published/worlds/chess/chess.ddd" 2>/dev/null; }

publish "$off"
check 'a commit not in master is refused' '[ $code != 0 ] && [ ! -e "$LIVE/published" ] && [[ $(last) == *"not in origin/master"* ]]'
publish 0000000000000000000000000000000000000000
check 'an unknown commit is refused' '[ $code != 0 ] && [ ! -e "$LIVE/published" ]'
publish --norestart
check 'an unknown argument is refused' '[ $code = 2 ] && [ ! -e "$LIVE/published" ]'
publish "$c1"
check 'a commit is published, recorded and served' '[ $code = 0 ] && [ "$(record)" = $c1 ] && [ "$(chess)" != "" ] && grep -q "server: \"web3d.jondgoodwin.com:40002\"" "$WWW/worlds/chess/chess.ddd"'
check 'and both servers restarted' '[[ $calls == *"restart pegasus-world-chess"* && $calls == *"restart pegasus-world-hubserver"* ]]'
publish "$c1"
check 'the same commit does nothing' '[ $code = 0 ] && [ -z "$calls" ] && [[ $(last) == *"nothing to do"* ]]'
publish "$c2"
check 'a newer one restarts only what changed' '[ $code = 0 ] && [ "$(record)" = $c2 ] && [ "$calls" = "restart pegasus-world-chess" ]'
publish "$c1"
check 'an older one is passed over, exit 0' '[ $code = 0 ] && [ -z "$calls" ] && [ "$(record)" = $c2 ] && [[ $(chess) == *two* && $(last) == *"newer than"* ]]'
echo "$off" > "$LIVE/published.commit"
publish "$c2"
check 'a published commit neither before nor after: nonzero' '[ $code != 0 ] && [ -z "$calls" ] && [[ $(last) == *"neither before nor after"* ]]'
echo "$c2" > "$LIVE/published.commit"
publish "$broken"
check 'a commit that fails its check publishes nothing' '[ $code != 0 ] && [ -z "$calls" ] && [ "$(record)" = $c2 ] && [ -f "$LIVE/published/worlds/gallery/gallery.state.ddd" ]'
rm "$LIVE/published.commit"
publish "$c2"
check 'no record counts as older' '[ $code = 0 ] && [ "$(record)" = $c2 ]'

# ---- one at a time
( exec 9> "$LIVE/publish.lock"; flock 9; sleep 5; : > "$t/freed" ) &
sleep 1
publish "$c2"
check 'a second run waits' '[ $code = 0 ] && [ -e "$t/freed" ]'
wait
echo "$c1" > "$LIVE/published.commit"; echo stale > "$LIVE/published/worlds/chess/chess.ddd"
PRETEND_SLEEP=60 setsid bash "$t/publish-worlds.sh" "$c2" > /dev/null 2>&1 &
holder=$!
: > "$t/calls"
for _ in $(seq 100); do [ -s "$t/calls" ] && break; sleep 0.2; done
kill -9 -- "-$holder"; wait "$holder" 2>/dev/null
began=$SECONDS
publish "$c2"
check 'a lock left by a killed program does not block' '[ $code = 0 ] && [ $((SECONDS - began)) -lt 30 ]'

# ---- without a commit, and --no-restart
publish --no-restart
check 'without a commit: the latest; --no-restart restarts nothing' '[ $code = 0 ] && [ "$(record)" = $c3 ] && [ -z "$calls" ] && [[ $(last) == *"not restarted: pegasus-world-hubserver"* ]]'

# ---- a unit that doesn't start
echo aside >> "$LIVE/published/worlds/chess/chess.ddd"; : > "$t/dead/pegasus-world-chess"
publish
check 'a unit that does not start: nonzero, named, published.old named' '[ $code != 0 ] && [[ $(last) == *"NOT ACTIVE: pegasus-world-chess."*"published.old"* ]]'
check 'and the published copy stays' '[ "$(record)" = $c3 ] && [[ $(cat "$LIVE/published.old/worlds/chess/chess.ddd") == *aside* && $(chess) != *aside* ]]'
publish "$c3"
check 'the same commit again, the unit still down: nonzero' '[ $code != 0 ] && [[ $(last) == *"NOT ACTIVE"* ]]'
publish "$c1"
check 'an older one is passed over with exit 0 whatever the units do' '[ $code = 0 ] && [ -z "$calls" ] && [ "$(record)" = $c3 ]'
rm "$t/dead/pegasus-world-chess"

# ---- the install step of update-server.sh: publish-worlds.sh comes with the programs, and the record says what runs
H=$t/home; P=$H/pegasus; S=$P/server
mkdir -p "$S/bin" "$S/src/tools/deploy/remote" "$P/live/data" "$P/live/bin" "$P/old/bin"
ln -s "$P/old" "$P/current"
git -C "$S/src" init -q -b master
echo 'the publisher of this commit' > "$S/src/tools/deploy/remote/publish-worlds.sh"
git -C "$S/src" add -A; git -C "$S/src" commit -q -m p; pc=$(git -C "$S/src" rev-parse HEAD)
k=$(printf 'a%.0s' $(seq 40))
echo old > "$P/old/bin/pegasusserver"; echo old > "$P/old/bin/accountservice"; echo 'the old publisher' > "$P/live/bin/publish-worlds.sh"
install_step() {   # install_step <what the new programs say>
  echo "$pc" > "$S/bin/built"
  echo "$1" > "$S/bin/pegasusserver.new"; echo "$1" > "$S/bin/accountservice.new"
  out=$(HOME=$H PATH=$t/fast:$PATH bash "$SERVER" install "$pc" "$k" 2>&1); code=$?
}
echo "0123 $k" > "$S/bin/installed"
install_step bad
check 'install that does not answer: the old programs, record and publisher stay' '[ $code != 0 ] && [ "$(cat "$S/bin/installed")" = "0123 $k" ] && [ "$(cat "$S/bin/pegasusserver")" = old ] && [ "$(cat "$P/live/bin/publish-worlds.sh")" = "the old publisher" ]'
install_step good
check 'install: the record says commit and Cone' '[ $code = 0 ] && [ "$(cat "$S/bin/installed")" = "$pc $k" ]'
check 'install: that commit'\''s publish-worlds.sh is in live/bin, runnable' '[ "$(cat "$P/live/bin/publish-worlds.sh")" = "the publisher of this commit" ] && [ -x "$P/live/bin/publish-worlds.sh" ] && [ ! -e "$P/live/bin/publish-worlds.sh.new" ]'

if [ $fails != 0 ]; then echo "$fails FAILED"; exit 1; fi
echo "all passed"

#!/bin/bash
# Publishes worlds from their own repository (island-worlds, private; the key on the server can only read it). Run on the web server:
#   publish-worlds.sh [<commit>] [--no-restart]
# Fetches, makes the published copy of the worlds named below and of the parts they use from that commit (40 digits, in master) or,
# without one, from the latest master, checks that each world's files are there, puts the copy where the world servers and nginx read
# it, and restarts the servers of the worlds that changed. The published commit is written in live/published.commit.
# With a commit it never goes back: if a newer one is published it says so and changes nothing (exit 0), and the same one is left as
# it is. Unless --no-restart, every world server must be active after publishing, or for the same one again (so a failed restart
# doesn't read as done on a second run); it says which isn't and the exit code is not 0.
# Only one runs at a time: another waits for it, up to 15 minutes.
# A saved state (a server's --store) is never read, sent or changed here. Published files can be read by anyone on the web, so a world
# or a shelf of parts is published only by being named here.
# In the published copy a world names its server in place of its state file; the state file stays beside it (a client reads the rules).
# tools/update.ps1 puts this file in ~/pegasus/live/bin with the server programs.
set -euo pipefail
WORLDS="chess:40002:pegasus-world-chess gallery:40001:pegasus-world-hubserver"   # world:port:unit
SHELVES="recreation"                                                               # folders of parts/, with the file of the same name
HOST=web3d.jondgoodwin.com
LIVE=/home/ubuntu/pegasus/live
REPO=$LIVE/island-worlds
OUT=$LIVE/published
NEW=$LIVE/published.new
WWW=/var/www/web3d
export GIT_SSH_COMMAND="ssh -i /home/ubuntu/.ssh/island_worlds_read -o IdentitiesOnly=yes"

commit=""; restart=1
for a in "$@"; do
  if [ "$a" = --no-restart ]; then restart=0
  elif [ -z "$commit" ] && [[ $a =~ ^[0-9a-fA-F]{40}$ ]]; then commit=${a,,}
  else echo "publish-worlds: give [<40-digit commit>] [--no-restart], not '$a'; nothing published"; exit 2; fi
done

# one at a time: the lock is gone when this program ends, however it ends
exec 9> "$LIVE/publish.lock"
flock -w 900 9 || { echo "publish-worlds: another publish is still running after 15 minutes; nothing published"; exit 1; }

published() { cat "$LIVE/published.commit" 2>/dev/null || true; }   # the commit the published copy was made from, if recorded
in_history() { git -C "$REPO" merge-base --is-ancestor "$1" "$2" 2>/dev/null; }   # $1 is $2 or before it
# every world server active, each given 10 s; one that isn't is named
check_units() {
  local w name port unit bad=""
  for w in $WORLDS; do
    IFS=: read -r name port unit <<< "$w"
    for _ in $(seq 10); do systemctl is-active --quiet "$unit" && continue 2; sleep 1; done
    bad="$bad $unit"
  done
  if [ -n "$bad" ]; then
    echo "publish-worlds: NOT ACTIVE:$bad. The published copy stays as it is; the one before it is in $OUT.old"
    exit 1
  fi
}

git -C "$REPO" fetch -q origin master
if [ -n "$commit" ]; then
  in_history "$commit" origin/master || { echo "publish-worlds: $commit is not in origin/master; nothing published"; exit 1; }
  have=$(published)
  if [ -n "$have" ] && [ -d "$OUT" ]; then
    if [ "$have" = "$commit" ]; then
      [ $restart = 0 ] || check_units
      echo "publish-worlds: nothing to do, ${commit:0:8} is published"; exit 0
    elif in_history "$commit" "$have"; then
      echo "publish-worlds: nothing published: ${have:0:8} is published, newer than ${commit:0:8}"; exit 0
    elif ! in_history "$have" "$commit"; then
      echo "publish-worlds: nothing published: ${have:0:8} is published, which is neither before nor after ${commit:0:8}"; exit 1
    fi
  fi
fi
git -C "$REPO" checkout -q --detach "${commit:-origin/master}"
rm -rf "$NEW"
mkdir -p "$NEW/worlds" "$NEW/parts"
for s in $SHELVES; do cp -r "$REPO/parts/$s" "$REPO/parts/$s.ddd" "$NEW/parts/"; done
for w in $WORLDS; do
  IFS=: read -r name port unit <<< "$w"
  cp -r "$REPO/worlds/$name" "$NEW/worlds/"
  sed "s|worldState(file: \"$name.state.ddd\")|worldState(server: \"$HOST:$port\")|" "$REPO/worlds/$name/$name.ddd" > "$NEW/worlds/$name/$name.ddd"
  grep -q "worldState(server: \"$HOST:$port\")" "$NEW/worlds/$name/$name.ddd" || { echo "publish-worlds: $name does not name its state file as expected; nothing published"; exit 1; }
  test -f "$NEW/worlds/$name/$name.state.ddd" || { echo "publish-worlds: $name has no state file; nothing published"; exit 1; }
done

partsChanged=0
diff -rq "$NEW/parts" "$OUT/parts" > /dev/null 2>&1 || partsChanged=1
changed=""
for w in $WORLDS; do
  IFS=: read -r name port unit <<< "$w"
  if ! diff -rq "$NEW/worlds/$name" "$OUT/worlds/$name" > /dev/null 2>&1; then changed="$changed $unit"
  elif [ $partsChanged = 1 ] && grep -q 'import "../../parts' "$NEW/worlds/$name/$name.ddd"; then changed="$changed $unit"; fi
done

rm -rf "$OUT.old"
rm -f "$LIVE/published.commit"      # no record while the copy changes
if [ -d "$OUT" ]; then mv "$OUT" "$OUT.old"; fi
mv "$NEW" "$OUT"
sudo mkdir -p "$WWW/parts" "$WWW/worlds"
sudo cp -r "$OUT/parts/." "$WWW/parts/"
sudo cp -r "$OUT/worlds/." "$WWW/worlds/"
sudo chmod -R a+rX "$WWW/parts" "$WWW/worlds"
git -C "$REPO" rev-parse HEAD > "$LIVE/published.commit.new"
mv -f "$LIVE/published.commit.new" "$LIVE/published.commit"
said="published $(git -C "$REPO" log -1 --format='%h %s')"

if [ $restart = 0 ]; then
  if [ -z "$changed" ]; then echo "$said; nothing changed"; else echo "$said; changed, not restarted:$changed"; fi
  exit 0
fi
for u in $changed; do sudo systemctl restart "$u" || true; done      # one that fails is named below
[ -z "$changed" ] || sleep 2      # so that one that falls over at once is not taken for active
check_units
if [ -z "$changed" ]; then echo "$said; nothing changed"; else echo "$said; restarted and active:$changed"; fi

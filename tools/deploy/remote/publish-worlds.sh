#!/bin/bash
# Publishes worlds from their own repository (island-worlds, private; the key on the server can only read it). Run on the web server:
#   publish-worlds.sh [--no-restart]
# Fetches the latest master, makes the published copy of the worlds named below and of the parts they use, checks that each world's files
# are there, puts the copy where the world servers and nginx read it, and restarts the servers of the worlds that changed.
# A saved state (a server's --store) is never read, sent or changed here. Published files can be read by anyone on the web, so a world
# or a shelf of parts is published only by being named here.
# In the published copy a world names its server in place of its state file; the state file stays beside it (a client reads the rules).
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

git -C "$REPO" fetch -q origin master
git -C "$REPO" checkout -q --detach origin/master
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
if [ -d "$OUT" ]; then mv "$OUT" "$OUT.old"; fi
mv "$NEW" "$OUT"
sudo mkdir -p "$WWW/parts" "$WWW/worlds"
sudo cp -r "$OUT/parts/." "$WWW/parts/"
sudo cp -r "$OUT/worlds/." "$WWW/worlds/"
sudo chmod -R a+rX "$WWW/parts" "$WWW/worlds"
echo "published $(git -C "$REPO" log -1 --format='%h %s')"

if [ -z "$changed" ]; then echo "nothing changed"; exit 0; fi
if [ "${1:-}" = --no-restart ]; then echo "changed, not restarted:$changed"; exit 0; fi
for u in $changed; do
  sudo systemctl restart "$u"
  sleep 2
  echo "$u: $(systemctl is-active "$u")"
done

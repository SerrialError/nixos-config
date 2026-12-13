#!/usr/bin/env bash
# One-shot migration of the Floorp profile to LibreWolf (Dec 2026, nixpkgs
# dropped floorp-bin). Copies the whole profile: history, bookmarks, cookies and
# site data, open tabs, extensions + their data, Firefox Sync login, permissions,
# form history, certificates, DRM plugins.
#
# Floorp workspaces don't exist in LibreWolf, and tabs in inactive workspaces
# are stored as hidden — they would come back invisible. They are turned into
# native tab groups instead (one per workspace, named after it, the active one
# expanded).
#
# Run with Floorp CLOSED, before or after the rebuild that installs LibreWolf
# (home-manager-owned files — user.js, chrome/userChrome.css, profiles.ini — are
# never touched). The Floorp profile is left as-is as a backup.
#
#   scripts/migrate-floorp-to-librewolf.sh [--force]
set -euo pipefail

src="$HOME/.floorp/default"
dst="$HOME/.librewolf/default"
force=${1:-}

die() {
  echo "error: $*" >&2
  exit 1
}

[[ -f $src/places.sqlite ]] || die "no Floorp profile at $src"
# The `lock` symlink (-> <ip>:+<pid>) is left behind on exit; only a live PID
# means Floorp is still running.
lock_pid=$(readlink "$src/lock" 2>/dev/null | sed -n 's/.*:+\([0-9]*\)$/\1/p')
if [[ -n $lock_pid ]] && kill -0 "$lock_pid" 2>/dev/null; then
  die "Floorp is still running (pid $lock_pid) — close it first"
fi
pgrep -u "$USER" -x librewolf >/dev/null && die "LibreWolf is running — close it first"
if [[ -f $dst/places.sqlite && $force != --force ]]; then
  die "$dst already has browsing data; re-run with --force to overwrite it"
fi

mkdir -p "$dst"
echo "copying $src -> $dst"
# Excluded: home-manager-managed files, lock files, caches/indexes Firefox
# rebuilds (and which embed the old paths), and Floorp-only state.
rsync -a \
  --exclude=/user.js \
  --exclude=/chrome/userChrome.css \
  --exclude=/.keep \
  --exclude=/lock \
  --exclude=/.parentlock \
  --exclude=/compatibility.ini \
  --exclude=/addonStartup.json.lz4 \
  --exclude=/startupCache \
  --exclude=/pkcs11.txt \
  --exclude='/floorp*' \
  --exclude=/Workspaces \
  --exclude=/workspaces \
  "$src/" "$dst/"

# Absolute profile paths (extension rootURIs, download dirs, …).
for f in "$dst/extensions.json" "$dst/prefs.js"; do
  [[ -f $f ]] && sed -i "s#$HOME/.floorp/default#$HOME/.librewolf/default#g" "$f"
done
# Sync device name: "… Floorp on <host>" -> "… LibreWolf on <host>".
sed -i '/identity.fxaccounts.account.device.name/s/Floorp/LibreWolf/' "$dst/prefs.js"

# Session: the newest of the clean-shutdown file and the crash-recovery file.
session=$(ls -t "$src/sessionstore.jsonlz4" "$src"/sessionstore-backups/recovery.{jsonlz4,baklz4} 2>/dev/null | head -1 || true)
if [[ -n $session ]]; then
  echo "converting session $session (workspaces -> tab groups)"
  ws_store=$(sed -n 's/^user_pref("floorp.workspaces.v4.store", "\(.*\)");$/\1/p' "$src/prefs.js")
  tmp=$(mktemp -d)
  trap 'rm -rf "$tmp"' EXIT
  cat >"$tmp/convert.py" <<'PY'
import json, sys, time, lz4.block

src, dst, ws_raw = sys.argv[1], sys.argv[2], sys.argv[3]

def read(p):
    d = open(p, "rb").read()
    assert d[:8] == b"mozLz40\0", "not a mozlz4 file"
    return json.loads(lz4.block.decompress(d[8:]))

def write(p, obj):
    raw = json.dumps(obj, separators=(",", ":")).encode()
    open(p, "wb").write(b"mozLz40\0" + lz4.block.compress(raw))

names = {}
order = []
if ws_raw:
    store = json.loads(json.loads('"' + ws_raw + '"'))  # unescape the pref string
    for wid, meta in store.get("data", []):
        names[wid] = meta.get("name") or "Workspace"
        order.append(wid)

colors = ["blue", "purple", "cyan", "orange", "yellow", "pink", "green", "red", "grey"]
stamp = int(time.time() * 1000)
counter = 0

def convert(win):
    global counter
    tabs = win.get("tabs", [])
    sel = win.get("selected", 1) - 1
    selected = tabs[sel] if 0 <= sel < len(tabs) else None
    for t in tabs:
        t.pop("hidden", None)
    pinned = [t for t in tabs if t.get("pinned")]
    rest = [t for t in tabs if not t.get("pinned")]
    wss = []
    for t in rest:
        w = t.get("floorpWorkspaceId")
        if w not in wss:
            wss.append(w)
    if len(wss) <= 1:
        return
    wss.sort(key=lambda w: order.index(w) if w in order else len(order))
    active = (selected or {}).get("floorpWorkspaceId") or win.get("floorpLastShowWorkspaceId")
    groups = list(win.get("groups", []))
    new = list(pinned)
    for i, w in enumerate(wss):
        members = [t for t in rest if t.get("floorpWorkspaceId") == w]
        counter += 1
        gid = f"{stamp}-{counter}"
        groups.append({
            "id": gid,
            "name": names.get(w, "Workspace"),
            "color": colors[i % len(colors)],
            "collapsed": w != active,
            "saveOnWindowClose": True,
        })
        for t in members:
            t["groupId"] = gid
        new.extend(members)
    win["tabs"] = new
    win["groups"] = groups
    if selected is not None:
        win["selected"] = new.index(selected) + 1

s = read(src)
for w in s.get("windows", []) + s.get("_closedWindows", []):
    convert(w)
write(dst, s)
n = sum(len(w.get("tabs", [])) for w in s.get("windows", []))
g = sum(len(w.get("groups", [])) for w in s.get("windows", []))
print(f"  {len(s.get('windows', []))} windows, {n} tabs, {g} tab groups")
PY
  nix shell --impure \
    --expr '(import (builtins.getFlake "nixpkgs") { }).python3.withPackages (p: [ p.lz4 ])' \
    -c python3 -I "$tmp/convert.py" "$session" "$dst/sessionstore.jsonlz4" "$ws_store"
  # Make LibreWolf start from the converted file, not the copied raw backups.
  rm -f "$dst"/sessionstore-backups/recovery.{jsonlz4,baklz4}
else
  echo "warning: no session file found; open tabs will not be restored" >&2
fi

echo "done. Floorp profile left untouched at $src."

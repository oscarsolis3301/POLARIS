# store-update — `auto_major` (ops/contracts/never-stall.md § 5): the machine key that lets the
# machine kit move to a new MAJOR by itself. A fake machine: a store at 0.0.1, two joined fixture
# projects, a file:// channel. Proves: auto_major off → today's MAJOR line, no flip · on + a busy
# project → kit/next staged, no flip; the later --auto flips once it is quiet and says so · on + every
# project quiet → the session-start `update --auto` flips and prints the ✅ line · a vendored install
# with auto_major: on keeps its unchanged MAJOR notice and never moves.
# HERMETIC: one mktemp -d; HOME, USERPROFILE and CLAUDE_CONFIG_DIR are fakes; the machine layer is a
# fixture file (POLARIS_PREFS=$F/prefs), never the real preferences; CLAUDECODE=1 set on purpose.
# Fixture pattern: ops/tests/machine-update.cmd.
W="$(pwd)"
F="$(mktemp -d)"
trap 'rm -rf "$F"' EXIT
export HOME="$F/home" USERPROFILE="$F/home" CLAUDE_CONFIG_DIR="$F/cfg" POLARIS_PREFS="$F/prefs" CLAUDECODE=1
export PYTHONIOENCODING=utf-8 PYTHONDONTWRITEBYTECODE=1 POLARIS_UPDATE_NO_FANOUT=1
unset POLARIS_LAUNCHER POLARIS_LAZY POLARIS_ROOT POLARIS_AWAKE_HOME CI POLARIS_BOOTSTRAP POLARIS_KIT_SRC
unset POLARIS_UPDATE_REEXEC POLARIS_UPDATE_FORCE
mkdir -p "$HOME" "$CLAUDE_CONFIG_DIR"
: > "$F/prefs"
PH="$CLAUDE_CONFIG_DIR/polaris"
K="$PH/kit"
U="$F"; command -v cygpath >/dev/null 2>&1 && U="/$(cygpath -m "$F")"

# k-<v>.zip = this tree's kit/, its ops/VERSION stamped <v> and pointed at the fixture channel
python - "$W/kit" "$F" "file://$U/chan/VERSION" <<'PY'
import os, sys, zipfile
kit, out, chan = sys.argv[1], sys.argv[2], sys.argv[3]
def add(z, name, blob, mode=0o644):
    i = zipfile.ZipInfo(name, date_time=(2026, 1, 1, 0, 0, 0))
    i.create_system = 3
    i.external_attr = (0o100000 | mode) << 16
    z.writestr(i, blob)
files = []
for root, dirs, fs in os.walk(kit):
    dirs[:] = [d for d in dirs if d != "__pycache__"]
    for f in fs:
        p = os.path.join(root, f)
        files.append((os.path.relpath(p, kit).replace(os.sep, "/"), open(p, "rb").read().replace(b"\r\n", b"\n")))
for v in ("0.0.1", "1.0.0", "2.0.0"):
    with zipfile.ZipFile(os.path.join(out, "k-%s.zip" % v), "w", zipfile.ZIP_DEFLATED) as z:
        for rel, blob in files:
            if rel == "ops/VERSION":
                blob = ("version: %s\nchannel: %s\nchangelog: none\n" % (v, chan)).encode()
            add(z, "polaris-v5/" + rel, blob, 0o755 if rel in ("ops/polaris", "ops/install.sh") else 0o644)
        add(z, "__main__.py", b"print('fixture')\n")
PY
SHA() { POLARIS_HOME="$PH" bash -c ". \"$W/kit/ops/lib/store.sh\"; _sha256 \"\$1\"" _ "$1"; }
CHAN() { mkdir -p "$F/chan"
  printf 'version: %s\nzip: file://%s/k-%s.zip\nzip_sha256: %s\n' "$1" "$U" "$1" "$(SHA "$F/k-$1.zip")" > "$F/chan/VERSION"; }
OUT() { sed -e "s#$F#<F>#g" "$F/out" | sed 's/^/   /'; }
L() { local d="$1"; shift; ( cd "$d" && bash ops/polaris "$@" ) > "$F/out" 2>&1; echo "   rc=$?"; }
STATE() { printf '   current: %s · next: %s\n' "$(cat "$K/current")" "$(cat "$K/next" 2>/dev/null || echo none)"; }

POLARIS_HOME="$PH" bash -c ". \"$W/kit/ops/lib/store.sh\"; _store_put \"\$1\" 0.0.1 \"\$2\" && _store_flip 0.0.1" _ "$F/k-0.0.1.zip" "$(SHA "$F/k-0.0.1.zip")"
mkrepo() {
  ( git init -q -b main "$1" 2>/dev/null || { git init -q "$1"; git -C "$1" symbolic-ref HEAD refs/heads/main; }
    cd "$1" && git config user.email t@t && git config user.name t && echo x > a && git add a && git commit -qm init ) >/dev/null 2>&1
}
A="$F/a" B="$F/b" V="$F/v"
for p in "$A" "$B"; do
  mkrepo "$p"
  mkdir -p "$p/ops" "$p/.claude" "$p/.polaris/brain"
  printf '.polaris/\nops/board/\nops/SPRINT.md\n' > "$p/.gitignore"
  printf 'base: main\n' > "$p/ops/CONVENTIONS.md"
  cp "$W/kit/ops/launcher" "$p/ops/polaris"
  printf '<!-- POLARIS:BEGIN pointer -->\nThis project runs POLARIS from the kit on this computer.\n<!-- POLARIS:END -->\n' > "$p/CLAUDE.md"
done
mkrepo "$V"; mkdir -p "$V/ops"; cp -R "$W/kit/ops/lib" "$W/kit/ops/polaris" "$V/ops/"; printf 'base: main\n' > "$V/ops/CONVENTIONS.md"
printf 'version: 0.0.1\nchannel: file://%s/chan/VERSION\nchangelog: none\n' "$U" > "$V/ops/VERSION"
for c in backlog ready active review done blocked; do mkdir -p "$V/ops/board/$c"; done
mkdir -p "$PH/awake/repos"
printf '%s\n' "$A" > "$PH/awake/repos/1"; printf '%s\n' "$B" > "$PH/awake/repos/2"; printf '%s\n' "$V" > "$PH/awake/repos/3"
for p in "$A" "$B"; do
  L "$p" board-fm >/dev/null
  ( cd "$p" && git add -A && git commit -qm 'joined' ) >/dev/null 2>&1
done

echo '== auto_major unset (off): a MAJOR only asks =='
CHAN 1.0.0
L "$A" update --auto; OUT
STATE
echo '== auto_major: on, b has a card in flight: staged in kit/next, no flip =='
printf 'auto_major: on\n' > "$F/prefs"
rm -f "$PH/update-cache"
mkdir -p "$B/ops/board/active"; : > "$B/ops/board/active/T-1.md"
L "$A" update; OUT
STATE
echo '== b quiet: the session-start --auto flips the staged major and says so =='
rm -f "$B/ops/board/active/T-1.md"
L "$A" update --auto; OUT
STATE
echo '== auto_major: on, every project quiet: the session-start --auto applies the next major =='
CHAN 2.0.0
rm -f "$PH/update-cache"
L "$A" update --auto; OUT
STATE
echo '== a vendored install with auto_major: on: the unchanged notice, nothing moves =='
L "$V" update --auto; OUT
printf '   vendored version: %s\n' "$(sed -n 's/^version: //p' "$V/ops/VERSION")"

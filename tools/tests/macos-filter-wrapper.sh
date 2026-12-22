#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/tmc3500-wrapper.XXXXXX")
trap 'rm -f "$tmp/filter" "$tmp/wrapper" "$tmp/out" "$tmp/err" "$tmp/test.ppd"; rmdir "$tmp"' EXIT

sed "s|/Library/Printers/TMC3500/bin/rastertotmc3500|$tmp/filter|" \
    "$root/packaging/macos/rastertotmc3500mac" > "$tmp/wrapper"
cat > "$tmp/filter" <<'EOF'
#!/bin/sh
printf partial-job
echo 'ERROR: failed while rendering' >&2
exit 1
EOF
chmod +x "$tmp/filter"
printf 'test PPD\n' > "$tmp/test.ppd"
PPD="$tmp/test.ppd"
export PPD
if PPD="$tmp/missing.ppd" sh "$tmp/wrapper" > "$tmp/out" 2> "$tmp/err"; then
    echo "missing PPD was accepted" >&2
    exit 1
fi
test ! -s "$tmp/out"
grep -q 'missing CUPS PPD' "$tmp/err"
if sh "$tmp/wrapper" > "$tmp/out" 2> "$tmp/err"; then
    echo "failed filter was accepted" >&2
    exit 1
fi
test ! -s "$tmp/out"
grep -q 'failed while rendering' "$tmp/err"
cat > "$tmp/filter" <<'EOF'
#!/bin/sh
printf complete-job
echo 'INFO: no colour table; using provisional colours' >&2
EOF
if sh "$tmp/wrapper" > "$tmp/out" 2> "$tmp/err"; then
    echo "missing colour table was accepted" >&2
    exit 1
fi
test ! -s "$tmp/out"
cat > "$tmp/filter" <<'EOF'
#!/bin/sh
printf complete-job
echo 'PAGE: 1 1' >&2
EOF
sh "$tmp/wrapper" > "$tmp/out" 2> "$tmp/err"
test "$(cat "$tmp/out")" = complete-job

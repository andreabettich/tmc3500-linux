#!/bin/sh
set -eu

root=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/tmc3500-send-test.XXXXXX")
trap 'rm -f "$tmp/backend" "$tmp/config" "$tmp/job" "$tmp/args"; rmdir "$tmp"' EXIT

cat > "$tmp/backend" <<'EOF'
#!/bin/sh
test "$DEVICE_URI" = 'tmc3500://127.0.0.1:1234/?snmp-port=4321'
test "$TMC3500_CONFIG" = "$TEST_DIR/config"
printf '%s\n' "$@" > "$TEST_DIR/args"
EOF
chmod +x "$tmp/backend"
printf config > "$tmp/config"
printf job > "$tmp/job"
export TEST_DIR="$tmp" TMC3500_BACKEND_BIN="$tmp/backend"
sh "$root/tools/macos-send-job.sh" 'tmc3500://127.0.0.1:1234/?snmp-port=4321' \
    42 "$tmp/config" "$tmp/job"
test "$(sed -n '1p' "$tmp/args")" = 42
test "$(sed -n '4p' "$tmp/args")" = 1
test "$(sed -n '6p' "$tmp/args")" = "$tmp/job"
rm "$tmp/args"
if sh "$root/tools/macos-send-job.sh" 'tmc3500://127.0.0.1' '../42' "$tmp/config" "$tmp/job"; then
    echo "invalid job ID was accepted" >&2
    exit 1
fi
test ! -e "$tmp/args"

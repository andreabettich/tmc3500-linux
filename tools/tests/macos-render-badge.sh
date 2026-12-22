#!/bin/sh
set -eu

root=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/tmc3500-test.XXXXXX")
trap 'rm -f "$tmp/cupsfilter" "$tmp/filter" "$tmp/input.pdf" "$tmp/out.prn" "$tmp/cups-args" "$tmp/filter-args"; rmdir "$tmp"' EXIT

cat > "$tmp/cupsfilter" <<'EOF'
#!/bin/sh
printf '%s\n' "$@" > "$TEST_DIR/cups-args"
printf 'raster'
EOF
cat > "$tmp/filter" <<'EOF'
#!/bin/sh
printf '%s\n' "$@" > "$TEST_DIR/filter-args"
test -r "$TMC3500_COLOUR_DIR/matte-q1-preferred.lut"
test "$(cat "$6")" = raster
printf 'job'
EOF
chmod +x "$tmp/cupsfilter" "$tmp/filter"
printf 'pdf' > "$tmp/input.pdf"
export TEST_DIR="$tmp" CUPS_FILTER_BIN="$tmp/cupsfilter" TMC3500_FILTER_BIN="$tmp/filter"

sh "$root/tools/macos-render-badge.sh" "$tmp/input.pdf" "$tmp/out.prn"
test "$(cat "$tmp/out.prn")" = job
grep -Fx 'PageSize=Custom.106x275mm' "$tmp/cups-args"
grep -Fx 'TmQuality=Quality1' "$tmp/cups-args"
grep -F 'PageSize=Custom.106x275mm TmMediaForm=DieCutGap' "$tmp/filter-args"
if sh "$root/tools/macos-render-badge.sh" "$tmp/input.pdf" "$tmp/out.prn"; then
    echo "existing output was overwritten" >&2
    exit 1
fi
test "$(cat "$tmp/out.prn")" = job
rm "$tmp/out.prn"
export TMC3500_FILTER_BIN=/usr/bin/false
if sh "$root/tools/macos-render-badge.sh" "$tmp/input.pdf" "$tmp/out.prn"; then
    echo "filter failure was not reported" >&2
    exit 1
fi
test ! -e "$tmp/out.prn"
cat > "$tmp/filter" <<'EOF'
#!/bin/sh
echo 'WARNING: invalid table; using provisional colours' >&2
printf 'job'
EOF
export TMC3500_FILTER_BIN="$tmp/filter"
if sh "$root/tools/macos-render-badge.sh" "$tmp/input.pdf" "$tmp/out.prn"; then
    echo "colour-table fallback was accepted" >&2
    exit 1
fi
test ! -e "$tmp/out.prn"

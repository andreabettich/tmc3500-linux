#!/bin/sh
set -eu
PATH=/usr/bin:/bin:/usr/sbin:/sbin
LC_ALL=C
export PATH LC_ALL
unset CUPS_SERVER IPP_PORT

if [ "$#" -ne 1 ]; then
    echo "usage: sudo sh packaging/macos/install.sh PRINTER_IPV4" >&2
    exit 2
fi
if [ "$(id -u)" -ne 0 ] || [ "$(uname -s)" != Darwin ] || [ "$(uname -m)" != arm64 ]; then
    echo "Run as root on Apple Silicon macOS." >&2
    exit 1
fi
host=$1
case "$host" in
    ''|*[!0-9.]*)
        echo "Expected a numeric IPv4 printer address." >&2
        exit 2
        ;;
esac
if ! printf '%s\n' "$host" | awk -F. '
    NF != 4 { exit 1 }
    { for (i = 1; i <= 4; i++) if ($i !~ /^[0-9]+$/ || length($i) > 3 || $i + 0 > 255) exit 1 }
'; then
    echo "Expected a numeric IPv4 printer address." >&2
    exit 2
fi
root=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
base=/Library/Printers/TMC3500
state=/private/var/db/tmc3500-macos
filter=/usr/libexec/cups/filter/rastertotmc3500mac
backend=/usr/libexec/cups/backend/tmc3500mac
queue=Epson-TM-C3500

for f in "$root/target/release/rastertotmc3500" "$root/target/release/tmc3500" \
    "$root/target/release/tmc3500ctl"; do
    if [ ! -x "$f" ]; then
        echo "Missing native binary $f; build the release binaries first." >&2
        exit 1
    fi
done
for p in "$base" "$filter" "$backend"; do
    if [ -e "$p" ] || [ -L "$p" ]; then
        echo "Refusing to overwrite existing path: $p" >&2
        exit 1
    fi
done
if ! lpstat -r >/dev/null 2>&1; then
    echo "CUPS scheduler is unavailable." >&2
    exit 1
fi
if lpstat -p "$queue" >/dev/null 2>&1; then
    echo "Refusing to overwrite existing queue: $queue" >&2
    exit 1
fi
if [ -e "$state" ] || [ -L "$state" ]; then
    if [ ! -d "$state" ] || [ -L "$state" ] || [ "$(stat -f '%u %Lp' "$state")" != "0 700" ]; then
        echo "Existing state directory must be root-owned, mode 700, and not a symlink: $state" >&2
        exit 1
    fi
else
    install -d -o root -g wheel -m 0700 "$state"
fi
install -d -o root -g wheel -m 0755 "$base" "$base/bin" "$base/colour"
printf 'tmc3500 macOS queue installation\n' > "$base/installation"
chmod 0644 "$base/installation"
trap 'echo "Installation incomplete; inspect the queue and use packaging/macos/uninstall.sh before retrying." >&2' EXIT
install -o root -g wheel -m 0755 "$root/target/release/rastertotmc3500" "$base/bin/rastertotmc3500"
install -o root -g wheel -m 0755 "$root/target/release/tmc3500" "$base/bin/tmc3500"
install -o root -g wheel -m 0755 "$root/target/release/tmc3500ctl" "$base/bin/tmc3500ctl"
for f in "$root"/packaging/colour/*.lut; do
    install -o root -g wheel -m 0644 "$f" "$base/colour/"
done
sh "$root/packaging/macos/make-ppd.sh" > "$base/tmc3500.ppd"
chmod 0644 "$base/tmc3500.ppd"
cat > "$base/tmc3500.toml" <<EOF
[printer]
host = "$host"
queue = "$queue"

[alerts]
dir = "$base/alert.d"
state_dir = "$state"
EOF
chmod 0644 "$base/tmc3500.toml"
install -o root -g wheel -m 0755 "$root/packaging/macos/rastertotmc3500mac" "$filter"
install -o root -g wheel -m 0700 "$root/packaging/macos/tmc3500mac" "$backend"
lpadmin -p "$queue" -D "Epson TM-C3500" -v "tmc3500mac://$host:9100" -P "$base/tmc3500.ppd" \
    -o printer-error-policy=stop-printer -o printer-is-shared=false -E
trap - EXIT
echo "Created queue $queue. No test job was sent."

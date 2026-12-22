#!/bin/sh
set -eu
PATH=/usr/bin:/bin:/usr/sbin:/sbin
LC_ALL=C
export PATH LC_ALL
unset CUPS_SERVER IPP_PORT

if [ "$#" -ne 0 ] || [ "$(id -u)" -ne 0 ] || [ "$(uname -s)" != Darwin ]; then
    echo "usage: sudo sh packaging/macos/uninstall.sh (on macOS)" >&2
    exit 2
fi
base=/Library/Printers/TMC3500
state=/private/var/db/tmc3500-macos
queue=Epson-TM-C3500
if [ ! -f "$base/installation" ] || [ -L "$base" ] || [ -L "$base/installation" ]; then
    echo "No verified TMC3500 installation found; nothing removed." >&2
    exit 1
fi
if ! lpstat -r >/dev/null 2>&1; then
    echo "CUPS scheduler is unavailable; cannot safely inspect jobs." >&2
    exit 1
fi
if lpstat -p TM-C3500-Badge >/dev/null 2>&1; then
    echo "Legacy TM-C3500-Badge queue exists; refusing to remove its driver." >&2
    exit 1
fi
if lpstat -p "$queue" >/dev/null 2>&1; then
    if ! lpstat -v "$queue" | grep -q '^device for Epson-TM-C3500: tmc3500mac://'; then
        echo "Queue device was changed; refusing to remove it." >&2
        exit 1
    fi
    cupsreject "$queue"
    jobs=$(lpstat -W not-completed -o "$queue")
    if [ -n "$jobs" ]; then
        echo "Queue still has jobs; resolve them before uninstalling. It now rejects new jobs." >&2
        exit 1
    fi
    lpadmin -x "$queue"
fi
rm -f /usr/libexec/cups/backend/tmc3500mac /usr/libexec/cups/filter/rastertotmc3500mac
rm -f "$base/bin/rastertotmc3500" "$base/bin/tmc3500" "$base/bin/tmc3500ctl"
for f in "$base"/colour/*.lut; do
    [ ! -e "$f" ] || rm -f "$f"
done
rm -f "$base/tmc3500.ppd" "$base/tmc3500.toml" "$base/installation"
rmdir "$base/bin" "$base/colour" "$base" 2>/dev/null || \
    echo "Additional files remain in $base and were not removed." >&2
echo "Queue and driver removed. Restart markers remain in $state; inspect them before deleting."

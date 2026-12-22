#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
install_queue=$(sed -n 's/^queue=//p' "$root/packaging/macos/install.sh")
uninstall_queue=$(sed -n 's/^queue=//p' "$root/packaging/macos/uninstall.sh")
case "$install_queue" in
    ''|*[!A-Za-z0-9_-]*)
        echo "Invalid CUPS queue identifier: $install_queue" >&2
        exit 1
        ;;
esac
test "$install_queue" = "$uninstall_queue"
grep -Fq ' -D "Epson TM-C3500" ' "$root/packaging/macos/install.sh"
grep -Fq "^device for $install_queue: tmc3500mac://" "$root/packaging/macos/uninstall.sh"
grep -Fq 'lpstat -p TM-C3500-Badge' "$root/packaging/macos/uninstall.sh"

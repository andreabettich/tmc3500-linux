#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/tmc3500-ppd.XXXXXX")
trap 'rm -f "$tmp/tmc3500.ppd"; rmdir "$tmp"' EXIT

sh "$root/packaging/macos/make-ppd.sh" > "$tmp/tmc3500.ppd"
grep -Fx '*DefaultPageSize: Badge106x275mm' "$tmp/tmc3500.ppd"
grep -Fx '*DefaultTmQuality: Quality1' "$tmp/tmc3500.ppd"
grep -Fx '*DefaultResolution: 720x360dpi' "$tmp/tmc3500.ppd"
grep -Fx '*DefaultTmCoating: Matte' "$tmp/tmc3500.ppd"
grep -Fx '*DefaultTmAfterPrint: CutEveryPage' "$tmp/tmc3500.ppd"
grep -Fx '*DefaultTmBidirectional: True' "$tmp/tmc3500.ppd"
grep -Fx '*DefaultTmBandingReduction: False' "$tmp/tmc3500.ppd"
grep -F '*PageSize Badge106x275mm/' "$tmp/tmc3500.ppd"
grep -F '*PaperDimension Badge106x275mm:' "$tmp/tmc3500.ppd"
if [ "$(uname -s)" = Darwin ]; then
    /usr/bin/cupstestppd -I filters -q "$tmp/tmc3500.ppd"
fi

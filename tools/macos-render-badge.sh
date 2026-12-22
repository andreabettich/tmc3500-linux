#!/bin/sh
# Offline rendering only. This does not install a queue or contact a printer.
set -eu
umask 077

if [ "$#" -ne 2 ]; then
    echo "usage: sh tools/macos-render-badge.sh input.pdf output.prn" >&2
    exit 2
fi

root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
input=$1
output=$2
ppd="$root/packaging/ppd/tmc3500.ppd"
colour="$root/packaging/colour"
filter=${TMC3500_FILTER_BIN:-"$root/target/release/rastertotmc3500"}
cupsfilter=${CUPS_FILTER_BIN:-/usr/sbin/cupsfilter}
options='PageSize=Custom.106x275mm TmMediaForm=DieCutGap TmCoating=Matte TmQuality=Quality1 TmAfterPrint=CutEveryPage TmBidirectional=True TmBandingReduction=False TmColorMode=Preferred'

if [ ! -f "$input" ] || [ ! -r "$input" ]; then
    echo "input PDF is not readable: $input" >&2
    exit 1
fi
if [ -e "$output" ] || [ -L "$output" ]; then
    echo "output already exists: $output" >&2
    exit 1
fi
if [ ! -x "$filter" ] || [ ! -x "$cupsfilter" ] || [ ! -r "$colour/matte-q1-preferred.lut" ]; then
    echo "missing filter, cupsfilter, or matte Quality1 colour table; build the release filter first" >&2
    exit 1
fi

outdir=$(dirname -- "$output")
tmp=$(mktemp -d "$outdir/.tmc3500.XXXXXX")
trap 'rm -f "$tmp/raster" "$tmp/job" "$tmp/filter.log"; rmdir "$tmp"' EXIT
trap 'exit 1' HUP INT TERM

"$cupsfilter" -p "$ppd" -m application/vnd.cups-raster \
    -o PageSize=Custom.106x275mm -o TmQuality=Quality1 \
    -o orientation-requested=3 -- "$input" > "$tmp/raster"
test -s "$tmp/raster" || { echo "CUPS produced an empty raster" >&2; exit 1; }
if PPD="$ppd" TMC3500_COLOUR_DIR="$colour" "$filter" \
    1 local offline 1 "$options" "$tmp/raster" > "$tmp/job" 2> "$tmp/filter.log"; then
    cat "$tmp/filter.log" >&2
else
    cat "$tmp/filter.log" >&2
    exit 1
fi
if grep -Fq 'using provisional colours' "$tmp/filter.log"; then
    echo "refusing to save a job without the fitted colour table" >&2
    exit 1
fi
test -s "$tmp/job" || { echo "filter produced an empty job" >&2; exit 1; }
ln "$tmp/job" "$output"
echo "Offline job saved to $output; it has not been sent to a printer." >&2

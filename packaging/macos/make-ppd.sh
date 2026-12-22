#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
awk '
    /^\*cupsFilter2:/ {
        print "*cupsFilter2: \"application/vnd.cups-raster application/vnd.cups-raw 100 rastertotmc3500mac\""
        next
    }
    /^\*DefaultPageSize:/ { print "*DefaultPageSize: Badge106x275mm"; next }
    /^\*DefaultPageRegion:/ { print "*DefaultPageRegion: Badge106x275mm"; next }
    /^\*DefaultImageableArea:/ { print "*DefaultImageableArea: Badge106x275mm"; next }
    /^\*DefaultPaperDimension:/ { print "*DefaultPaperDimension: Badge106x275mm"; next }
    /^\*DefaultTmQuality:/ { print "*DefaultTmQuality: Quality1"; next }
    /^\*DefaultTmBandingReduction:/ { print "*DefaultTmBandingReduction: False"; next }
    /^\*DefaultResolution:/ { print "*DefaultResolution: 720x360dpi"; next }
    /^\*PageSize Label108/ {
        print
        print "*PageSize Badge106x275mm/106 x 275 mm Badge: \"<</PageSize[300.47244 779.52756]/ImagingBBox null>>setpagedevice\""
        next
    }
    /^\*PageRegion Label108/ {
        print
        print "*PageRegion Badge106x275mm/106 x 275 mm Badge: \"<</PageSize[300.47244 779.52756]/ImagingBBox null>>setpagedevice\""
        next
    }
    /^\*ImageableArea Label108/ {
        print
        print "*ImageableArea Badge106x275mm: \"0 0 300.47244 779.52756\""
        next
    }
    /^\*PaperDimension Label108/ {
        print
        print "*PaperDimension Badge106x275mm: \"300.47244 779.52756\""
        next
    }
    { print }
' "$root/packaging/ppd/tmc3500.ppd"

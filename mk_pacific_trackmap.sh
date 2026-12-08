#!/bin/bash
#=============================================================================#
# mk_pacific_trackmap.sh
#
# Writes pacific_tracks.fer, a Ferret script that maps every PX06, PX09,
# PX13 and PX31 XBT cruise (Auckland/East Cape, Suva, Hawaii, Seattle, SF,
# LA). Each cruise is read from its <line>/<YYMM>/stnpos.fer. Cruises
# without a stnpos.fer, or with an empty one, are skipped and listed.
#
# There is no p39 folder: the PX39 (Hawaii-Seattle) tracks are the
# ASHW/ESHW/ASW cruises inside p09, so PX39 is only a label on the map.
#
# Usage:
#   mk_pacific_trackmap.sh [xbt_root]
#
#   xbt_root defaults to the current directory. Paths in the .fer are
#   relative when run from the xbt root, otherwise they start with xbt_root.
#   The .fer is always written to the current directory.
#
# Brzenski: Dec 2026
#=============================================================================#

TRACK_LINES="p09 p31 p13 p06"

usage() {
    echo "Usage: mk_pacific_trackmap.sh [xbt_root]" >&2
}

###############################################################################
# fer_prefix ROOT
# The prefix for paths written into the .fer: empty for ".", otherwise ROOT
# with one trailing slash.
###############################################################################
fer_prefix() {
    local root="${1%/}"
    if [[ -z "$root" || "$root" == "." ]]; then
        echo ""
    else
        echo "$root/"
    fi
}

###############################################################################
# cruise_dirs ROOT LINE
# Prints the YYMM cruise folders of ROOT/LINE in date order (YY >= 50 is 19YY).
###############################################################################
cruise_dirs() {
    local d
    for d in "$1/$2"/[0-9][0-9][0-9][0-9]; do
        [[ -d "$d" ]] && basename "$d"
    done | awk '{ yy = substr($0, 1, 2) + 0; print (yy >= 50 ? 1900 : 2000) + yy, $0 }' \
         | sort -n -k1,1 -k2,2 | awk '{ print $2 }'
}

###############################################################################
# cruise_block PATH NPTS
# The Ferret lines that plot one stnpos.fer file.
###############################################################################
cruise_block() {
    echo "file/form=\"(f8.3,1x,f8.3)\"/variables=\"lat,long\" \"$1\""
    echo "plot/over/vs/symbol=21/siz=0.03/i=1:$2/nolab long,lat"
    echo "cancel data/all"
}

###############################################################################
# line_blocks ROOT LINE
# A comment line, then one cruise_block for every cruise of LINE with points.
# Skipped cruises are listed on stderr.
###############################################################################
line_blocks() {
    local root="$1" line="$2" prefix yymm f
    prefix=$(fer_prefix "$root")
    echo "! ---- $line ----"
    for yymm in $(cruise_dirs "$root" "$line"); do
        f="$root/$line/$yymm/stnpos.fer"
        if [[ ! -e "$f" ]]; then
            echo "skipped $line/$yymm: no stnpos.fer" >&2
        elif [[ ! -s "$f" ]]; then
            echo "skipped $line/$yymm: empty stnpos.fer" >&2
        else
            cruise_block "$prefix$line/$yymm/stnpos.fer" "$(wc -l < "$f")"
        fi
    done
}

###############################################################################
# write_fer ROOT
# The whole Ferret script: base map (as in ferstn.x's stn.fer), every cruise
# of every line in TRACK_LINES, labels, and the PNG frame.
###############################################################################
write_fer() {
    local root="$1" prefix line
    prefix=$(fer_prefix "$root")
    cat <<EOF
PPL DFLTFNT DR
! Written by mk_pacific_trackmap.sh on $(date +%Y-%m-%d)
ppl axlsze 0.18,.18
ppl pen 0,0      ! white background
ppl pen 1,1      ! black text
ppl labset .20,.20,.20,.20
set win/asp=1.40
set region/x=170E:245E/y=40S:50N
ppl axlabp -1, 1
ppl axlint 2, 2
set data "${prefix}etopo5.nc"
contour/set/fill/nolab/nokey/lev=(-200,10000,10000)/palette="lightgreyscale"/overlay|overlay>/overlay|basemap> rose
ppl xfor, (i4,''lone'')
ppl yfor, (i4,''lat'')
ppl fill
contour/fill/nolab/nokey/lev=(0,10000,10000)/palette="dark_terrestrial"/overlay|overlay>/overlay|basemap> rose
cancel data/all
EOF
    for line in $TRACK_LINES; do
        line_blocks "$root" "$line"
    done
    cat <<'EOF'
! ---- labels: x(east), y, justify, angle, height, text ----
label 235,46.8,1,0,.20,"Seattle"
label 232,40,0,0,.20,"SF"
label 242.5,26,0,0,.20,"LA"
label 193,21.5,0,0,.20,"Hawaii"
label 176,-15.5,0,0,.20,"Suva"
label 181,-35.5,-1,0,.20,"Auckland"
label 181,-38.5,-1,0,.20,"East Cape"
label 208,35,0,38,.30,"@P2PX39"
label 190,8,0,62,.30,"@P2PX09"
! PX31 sits on top of the tracks, so it gets a white box, as on the old map.
polygon/over/nolab/nokey/palette=white {205.24,215.67,212.32,201.89}, {10.13,16.90,20.46,13.69}
label 210,14,0,38,.30,"@P2PX31"
label 220,-13,0,42,.30,"@P2PX13"
label 175.4,-28.5,0,81,.30,"@P2PX06"
FRAME/FILE="pacific_tracks.pdf"/FORMAT=PDF
EOF
}

main() {
    local root="${1:-.}" out="pacific_tracks.fer" tmp prefix line
    if [[ $# -gt 1 ]]; then
        usage
        exit 1
    fi
    if [[ ! -d "$root" ]]; then
        echo "mk_pacific_trackmap.sh: $root is not a directory" >&2
        usage
        exit 1
    fi
    if [[ ! -f "$root/etopo5.nc" ]]; then
        echo "mk_pacific_trackmap.sh: no etopo5.nc in $root (run from the xbt data root, or give it as the argument)" >&2
        exit 1
    fi

    # Write to a temp file first, so a failed run leaves no pacific_tracks.fer.
    tmp="$out.tmp.$$"
    if ! write_fer "$root" > "$tmp"; then
        rm -f "$tmp"
        exit 1
    fi
    mv "$tmp" "$out"

    prefix=$(fer_prefix "$root")
    for line in $TRACK_LINES; do
        echo "$line: $(grep -cF "\"$prefix$line/" "$out") cruises"
    done
    echo "Wrote $out. To make pacific_tracks.png:"
    echo "  pyferret -nodisplay -script $out"
    echo ""
    echo "To convert to .gif, use ImageMagick:"
    echo "convert -density 600 -background white -alpha remove \\"
    echo "        -alpha off -fuzz 10% -trim +repage -flatten  \\" 
    echo "        pacific_tracks.pdf pacific_tracks.gif"
    echo ""
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    main "$@"
fi

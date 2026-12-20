#!/usr/bin/env sh

# Build the vendored beepbox (install-stage audio cues) and install it into
# the image world (build/usr/local/bin/beepbox). The generic installer hook
# calls it at the install stages (started/success/failure/goodbye); it no-ops
# gracefully if no audio backend is present.

usage() {
    cat <<EOF
$0: [-b builddir] [-s srcdir] [-h]
Compile vendor/beepbox and install beepbox into the image world (build/).
  -b  build dir (world; beepbox lands in build/usr/local/bin)
  -s  beepbox source dir (default: vendor/beepbox)
EOF
}

BUILDDIR=""
SRCDIR="vendor/beepbox"

while getopts ":hb:s:" opt; do
    case $opt in
        h ) usage; exit 0 ;;
        b ) BUILDDIR=$OPTARG ;;
        s ) SRCDIR=$OPTARG ;;
        ? ) echo "[ERROR]: Invalid option: -${OPTARG}" >&2; usage; exit 1 ;;
    esac
done
shift $((OPTIND-1))

[ -z "$BUILDDIR" ] && { echo "[ERROR]: -b builddir required" >&2; usage; exit 1; }
BUILDDIR="$(cd "$BUILDDIR" && pwd)"
SRCDIR="$(cd "$SRCDIR" && pwd)"

CC="${CC:-cc}"
CFLAGS="${CFLAGS:--O2 -pipe}"

BIN="$BUILDDIR/usr/local/bin/beepbox"
mkdir -p "$(dirname "$BIN")"

echo "[05-beepbox] compiling $SRCDIR/beepbox.c"
"$CC" $CFLAGS -o "$BIN" "$SRCDIR/beepbox.c" || {
    echo "[ERROR]: beepbox compile failed" >&2
    exit 1
}
chmod 555 "$BIN"

echo "[05-beepbox] installed $BIN"

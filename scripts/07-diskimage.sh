#!/usr/bin/env sh

usage() {
    cat <<EOF
$0: [-b builddir] [-d distdir] [-n image-name] [-h]
Assemble a bootable GPT disk image (BIOS + UEFI) via mkimg(8):
  freebsd-boot (gptboot, BIOS) + freebsd-efi (ESP) + freebsd-ufs (rootfs).
The world lives in builddir/rootfs; intermediates (bootblocks/, root.fs) are
staged in builddir. Output: distdir/image-name (raw GPT image).
EOF
}

BUILDDIR=""
DISTDIR=""
NAME="vm.img"

while getopts ":hb:d:n:" opt; do
    case $opt in
        h ) usage; exit 0 ;;
        b ) BUILDDIR=$OPTARG ;;
        d ) DISTDIR=$OPTARG ;;
        n ) NAME=$OPTARG ;;
        ? ) echo "[ERROR]: Invalid option: -${OPTARG}" >&2
            usage
            exit 1 ;;
    esac
done
shift $((OPTIND-1))

if [ -z "$BUILDDIR" ] || [ -z "$DISTDIR" ]; then
    echo "[ERROR]: -b builddir, -d distdir required" >&2
    usage
    exit 1
fi

BUILDDIR="$(cd "$BUILDDIR" && pwd)"
# Create the output dir before resolving it: if it is missing, `cd` fails,
# DISTDIR becomes empty, and the image would land in / . Guard against that.
mkdir -p "$DISTDIR" || { echo "[ERROR]: cannot create distdir $DISTDIR" >&2; exit 1; }
DISTDIR="$(cd "$DISTDIR" && pwd)"
[ -n "$DISTDIR" ] || { echo "[ERROR]: distdir $DISTDIR did not resolve" >&2; exit 1; }
WORLD="$BUILDDIR/rootfs"
BLOCKS="$BUILDDIR/bootblocks"

# --- root filesystem image (UFS) from build/ ---
# The installer runs 'pkg bootstrap' and the install itself, which write to the
# root filesystem, so give it real free headroom. Auto-size from the actual
# content (which grows when 03-offline-packages.sh adds the offline .pkg repo)
# plus workspace headroom, with a floor. Override explicitly with ROOTFS_SIZE.
ROOTFS="$BUILDDIR/root.fs"
if [ -n "$ROOTFS_SIZE" ]; then
    IMGSIZE="$ROOTFS_SIZE"
else
    _mb=$(du -sm "$WORLD" | cut -f1)
    _headroom=${ROOTFS_HEADROOM_MB:-128}
    _floor=${ROOTFS_MIN_MB:-256}
    _need=$((_mb + _headroom))
    [ "$_need" -lt "$_floor" ] && _need=$_floor
    IMGSIZE="${_need}m"
    echo "[07-diskimage] rootfs auto-size: content ${_mb}m + headroom ${_headroom}m = ${IMGSIZE}"
fi
makefs -t ffs \
    -o version=2,bsize=32768,fsize=4096 \
    -o label=rootfs \
    -s "$IMGSIZE" \
    "$ROOTFS" "$WORLD"
[ $? -ne 0 ] && { echo "[ERROR]: makefs root.fs failed" >&2; exit 1; }

# --- assemble GPT disk: BIOS boot + UEFI ESP + UFS root ---
OUT="$DISTDIR/$NAME"
mkimg -s gpt \
    -b "$BLOCKS/pmbr" \
    -p freebsd-boot:="$BLOCKS/gptboot" \
    -p efi:="$BLOCKS/efi.img" \
    -p freebsd-ufs/rootfs:="$ROOTFS" \
    -o "$OUT"
[ $? -ne 0 ] && { echo "[ERROR]: mkimg failed" >&2; exit 1; }

echo "[07-diskimage] done. $OUT:"
ls -lh "$OUT"

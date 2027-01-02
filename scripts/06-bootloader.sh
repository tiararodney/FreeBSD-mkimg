#!/usr/bin/env sh

usage() {
    cat <<EOF
$0: [-b builddir] [-h]
Stage shared boot blocks (BIOS: pmbr/gptboot + cdboot; UEFI: ESP/loader.efi)
into builddir/bootblocks/, for later assembly into a disk image (mkimg) or a
bootable ISO (makefs -t cd9660). The world lives in builddir/rootfs/base;
boot blocks come from its boot/ dir (the installed world already ships them),
so no ISO is needed.

Target-specific root config (etc/fstab, boot/loader.conf) is NOT written here:
07-diskimage.sh and 08-isodisk.sh each stage their own copy of the base world
and write it there, so the two targets never contaminate each other.
EOF
}

BUILDROOT=""
DISTDIR=""

while getopts ":hb:d:" opt; do
    case $opt in
        h ) usage; exit 0 ;;
        b ) BUILDROOT=$OPTARG ;;
        d ) DISTDIR=$OPTARG ;;
        ? ) echo "[ERROR]: Invalid option: -${OPTARG}" >&2
            usage
            exit 1 ;;
    esac
done
shift $((OPTIND-1))

if [ -z "$BUILDROOT" ]; then
    echo "[ERROR]: -b builddir required" >&2
    usage
    exit 1
fi

BUILDROOT="$(cd "$BUILDROOT" && pwd)"

BLOCKS="$BUILDROOT/bootblocks"
mkdir -p "$BLOCKS"
WORLD="$BUILDROOT/rootfs/base"
SRCBOOT="$WORLD"/boot

# --- BIOS: MBR bootstrap + GPT boot loader ---
cp -Rp "$SRCBOOT/pmbr" "$BLOCKS/pmbr"
cp -Rp "$SRCBOOT/gptboot" "$BLOCKS/gptboot"
# cdboot: the no-emulation BIOS El Torito boot image, used by 08-isodisk.sh.
cp -Rp "$SRCBOOT/cdboot" "$BLOCKS/cdboot"

# --- UEFI: ESP (FAT) containing loader.efi as bootx64.efi ---
ESPDIR="$BLOCKS/esp"
mkdir -p "$ESPDIR/EFI/BOOT"
cp -Rp "$SRCBOOT/loader_lua.efi" "$ESPDIR/EFI/BOOT/BOOTX64.EFI"

# --- ESP image (FAT) for the freebsd-efi partition / UEFI boot image ---
# Do NOT pass -o fat_type=N: makefs -t msdos emits an UNRECOGNIZED filesystem
# when an explicit fat_type is given (verified: fstyp rejects it, so UEFI cannot
# load BOOTX64.EFI from it and the disc never boots past the firmware). Let
# makefs pick the FAT type; the image must be large enough to hold the loader.
makefs -t msdos -s 2m "$BLOCKS/efi.img" "$ESPDIR" || {
    echo "[ERROR]: makefs efi.img failed" >&2
    exit 1
}

# --- shared boot blocks staged. Root config (etc/fstab, boot/loader.conf) is
# written per-target by 07/08 into their own staged world copy. ---
echo "[06-bootloader] staged shared boot blocks at $BLOCKS/"
ls -la "$BLOCKS/"

#!/usr/bin/env sh

usage() {
    cat <<EOF
$0: [-b builddir] [-d distdir] [-n iso-name] [-h]
Assemble a bootable hybrid ISO (BIOS + UEFI) via makefs -t cd9660 from the
shared world in builddir/rootfs/base. Stages it into builddir/rootfs/iso
(hardlink copy), writes the ISO root config there (etc/fstab -> the cd9660
label, boot/loader.conf), and bakes that into an El Torito ISO with both a
BIOS (cdboot) and a UEFI (efi.img) boot image. Rock Ridge is required: without
it the cd9660 name mangling breaks the loader's /boot/lua/loader.lua lookup and
userboot fails to boot. The base tree is never mutated,
so isodisk and diskimage do not contaminate each other.

The ISO root is read-only cd9660; the installer writes only to its target and
/tmp, which is the normal install-ISO shape. Output: distdir/iso-name.
EOF
}

BUILDDIR=""
DISTDIR=""
NAME="vm.iso"
LABEL="FREEBSD_INSTALL"

while getopts ":hb:d:n:l:" opt; do
    case $opt in
        h ) usage; exit 0 ;;
        b ) BUILDDIR=$OPTARG ;;
        d ) DISTDIR=$OPTARG ;;
        n ) NAME=$OPTARG ;;
        l ) LABEL=$OPTARG ;;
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
# DISTDIR becomes empty, and the ISO would land in / . Guard against that.
mkdir -p "$DISTDIR" || { echo "[ERROR]: cannot create distdir $DISTDIR" >&2; exit 1; }
DISTDIR="$(cd "$DISTDIR" && pwd)"
[ -n "$DISTDIR" ] || { echo "[ERROR]: distdir $DISTDIR did not resolve" >&2; exit 1; }
WORLD="$BUILDDIR/rootfs/base"
BLOCKS="$BUILDDIR/bootblocks"

# --- stage a per-target world: hardlink copy of base + ISO root config ---
# Hardlinks keep this cheap and leave base immutable. Only etc/fstab and
# boot/loader.conf diverge. Writing into a hardlinked file would mutate the
# shared inode (and leak into base/disk), so we rm -f first, then write a fresh
# inode for the staged copy.
STAGE="$BUILDDIR/rootfs/iso"
rm -rf "$STAGE"
mkdir -p "$STAGE"
cp -al "$WORLD"/. "$STAGE"/ 2>/dev/null || cp -a "$WORLD"/. "$STAGE"/

# ISO root config. The fstab device name is the volume label, which makefs
# sets below; keep the two in sync (LABEL).
rm -f "$STAGE/etc/fstab" "$STAGE/boot/loader.conf"
cat > "$STAGE/etc/fstab" <<EOF
# Device                Mountpoint      FStype  Options         Dump    Pass
/dev/iso9660/$LABEL     /               cd9660  ro              0       0
EOF
# The loader's default is a 5s autoboot countdown; the installer needs none.
# On the ISO the root is the booted cd9660 itself: do not hunt for a disk
# kernel, and mount root promptly.
cat > "$STAGE/boot/loader.conf" <<'EOF'
autoboot_delay="0"
beastie_disable="YES"
loader_logo="none"
kernels_autodetect="NO"
vfs.mountroot.timeout="10"
# Serial console for Hyper-V / headless: loader AND kernel must both target it.
comconsole_speed="115200"
boot_multicons="YES"
boot_serial="YES"
console="comconsole,vidconsole"
# Kernel console: mark COM1 (uart0, 0x3f8) as a console (0x10), or the kernel
# (after the loader) will not write to serial and the pipe stays silent.
hint.uart.0.flags="0x10"
EOF

# --- hybrid El Torito ISO: BIOS (cdboot) + UEFI (efi.img) ---
# cdboot is the no-emulation BIOS boot image; efi.img is the FAT ESP staged by
# 06-bootloader.sh (holds EFI/BOOT/BOOTX64.EFI). Order matters: makefs makes
# the FIRST bootimage the El Torito default/initial entry and the rest secondary
# sections. Match FreeBSD's own disc1: BIOS (cdboot) is the default entry, EFI
# is a secondary section entry. Hyper-V Gen1 BIOS reads the default entry, and
# Gen2 UEFI walks the section headers to find the EFI entry -- the same layout
# disc1 uses to boot on both. (An EFI-first layout breaks Gen1 BIOS, which does
# not fall through to a secondary BIOS entry.)
OUT="$DISTDIR/$NAME"
makefs -t cd9660 \
    -o "bootimage=i386;$BLOCKS/cdboot" \
    -o no-emul-boot \
    -o "bootimage=efi;$BLOCKS/efi.img" \
    -o "label=$LABEL" \
    -o rockridge \
    -o isolevel=2 \
    "$OUT" "$STAGE"
[ $? -ne 0 ] && { echo "[ERROR]: makefs cd9660 failed" >&2; exit 1; }

echo "[08-isodisk] done. $OUT (label=$LABEL):"
ls -lh "$OUT"

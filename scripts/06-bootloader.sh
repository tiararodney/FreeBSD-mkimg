#!/usr/bin/env sh

usage() {
    cat <<EOF
$0: [-b builddir] [-h]
Stage boot blocks (BIOS: pmbr/gptboot; UEFI: ESP/loader.efi) into
builddir/bootblocks/, for later assembly into a GPT disk image via mkimg(8).
The world lives in builddir/rootfs; boot blocks come from its boot/ dir (the
installed world already ships them), so no ISO is needed. Also write the root
fstab and loader.conf into the world.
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
WORLD="$BUILDROOT/rootfs"
SRCBOOT="$WORLD"/boot

# --- BIOS: MBR bootstrap + GPT boot loader ---
cp -Rp "$SRCBOOT/pmbr" "$BLOCKS/pmbr"
cp -Rp "$SRCBOOT/gptboot" "$BLOCKS/gptboot"

# --- UEFI: ESP (FAT) containing loader.efi as bootx64.efi ---
ESPDIR="$BLOCKS/esp"
mkdir -p "$ESPDIR/EFI/BOOT"
cp -Rp "$SRCBOOT/loader_lua.efi" "$ESPDIR/EFI/BOOT/BOOTX64.EFI"

# --- ESP image (FAT12/16) for the freebsd-efi partition ---
makefs -t msdos -o fat_type=16 -s 512k "$BLOCKS/efi.img" "$ESPDIR" || {
    echo "[ERROR]: makefs efi.img failed" >&2
    exit 1
}

# --- root filesystem's /etc/fstab: real UFS root (not mfsroot) ---
# (Written into the world before makefs -t ffs; done here for visibility.)
cat > "$WORLD/etc/fstab" <<'EOF'
# Device                Mountpoint      FStype  Options         Dump    Pass
/dev/gpt/rootfs         /               ufs     rw              1       1
EOF

# --- /boot/loader.conf: skip the autoboot delay + boot menu (headless, unattended) ---
# The loader's default is a 5s autoboot countdown; the installer needs none.
cat > "$WORLD/boot/loader.conf" <<'EOF'
autoboot_delay="0"
beastie_disable="YES"
loader_logo="none"
EOF

echo "[06-bootloader] staged boot blocks at $BLOCKS/"
ls -la "$BLOCKS/"

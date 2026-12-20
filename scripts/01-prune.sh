#!/usr/bin/env sh

usage() {
    cat <<EOF
$0: [-b builddir] [-h]
Prune a build/ tree down for a mfsroot-sized installer image.
EOF
}

while getopts ":hb:" opt; do
    case $opt in
        h ) usage; exit 0 ;;
        b ) BUILDDIR=$OPTARG ;;
        ? ) echo "[ERROR]: Invalid option: -${OPTARG}" >&2
            usage
            exit 1 ;;
    esac
done
shift $((OPTIND-1))

if [ -z "$BUILDDIR" ]; then
    echo "[ERROR]: -b builddir required" >&2
    usage
    exit 1
fi

BUILDDIR="$(cd "$BUILDDIR" && pwd)"

# Drop large / non-essential trees
chflags -R noschg "$BUILDDIR" 2>/dev/null
rm -rf \
    "$BUILDDIR"/usr/src \
    "$BUILDDIR"/usr/ports \
    "$BUILDDIR"/usr/tests \
    "$BUILDDIR"/usr/include \
    "$BUILDDIR"/usr/lib32 \
    "$BUILDDIR"/usr/share/man \
    "$BUILDDIR"/usr/share/doc \
    "$BUILDDIR"/usr/share/examples \
    "$BUILDDIR"/usr/share/info \
    "$BUILDDIR"/usr/share/games \
    "$BUILDDIR"/rescue

# Drop static archives (no compiling happens on the live image)
find "$BUILDDIR"/usr/lib -name '*.a' -delete

# Drop device firmware blobs. A VM/box installer image has no real NIC/WiFi/SCSI
# hardware needing firmware -- all of boot/firmware here is Intel WiFi (iwm*/iwl*),
# pure cruft for a hypervisor guest. (Re-add selectively if bare-metal is a goal.)
rm -rf "$BUILDDIR"/boot/firmware

# Drop LLVM/Clang/lldb toolchain (not needed for a runtime installer)
rm -rf "$BUILDDIR"/usr/lib/clang \
       "$BUILDDIR"/usr/lib/libprivatellvm.so.* \
       "$BUILDDIR"/usr/lib/libprivateclang.so.* \
       "$BUILDDIR"/usr/lib/libprivatelldb.so.* \
       "$BUILDDIR"/usr/bin/clang* \
       "$BUILDDIR"/usr/bin/lld* \
       "$BUILDDIR"/usr/bin/lldb* \
       "$BUILDDIR"/usr/bin/llvm-*

# Narrow zoneinfo to common zones only
if [ -d "$BUILDDIR"/usr/share/zoneinfo ]; then
    find "$BUILDDIR"/usr/share/zoneinfo -type f \
        ! -name 'UTC' ! -name 'GMT*' ! -name 'Etc*' ! -name 'US*' \
        ! -name 'America*' ! -name 'Europe*' ! -name 'Factory' \
        -delete
fi

# Drop kernel debug symbols
find "$BUILDDIR"/boot/kernel -name '*.symbols' -delete 2>/dev/null
find "$BUILDDIR"/boot/kernel -name '*.debug' -delete 2>/dev/null

# Drop i18n/locale bloat (keep C/POSIX defaults)
rm -rf "$BUILDDIR"/usr/share/i18n \
       "$BUILDDIR"/usr/share/locale \
       "$BUILDDIR"/usr/share/dict \
       "$BUILDDIR"/usr/share/nls \
       "$BUILDDIR"/usr/share/misc/utf* \
       "$BUILDDIR"/usr/share/sendmail

# usr/share/misc: keep only termcap*/magic* (runtime deps for bsdinstall/bsdconfig)
if [ -d "$BUILDDIR"/usr/share/misc ]; then
    find "$BUILDDIR"/usr/share/misc -type f \
        ! -name 'termcap*' ! -name 'magic*' \
        -delete
fi

# pkg's chroot db / cache isn't needed in the live image
rm -rf "$BUILDDIR"/var/db/pkg/repo-*.sqlite \
       "$BUILDDIR"/var/cache/pkg

# The offline pkg repo (usr/freebsd-packages) is transient build cruft here:
# 03-offline-packages.sh runs AFTER prune and re-assembles it fresh from the
# cache/ISO. So wipe it here rather than carrying/stripping it through.
rm -rf "$BUILDDIR"/usr/freebsd-packages


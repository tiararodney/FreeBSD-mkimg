#!/usr/bin/env sh

# Stage the generic install entrypoint into the image world (build/).
#
# rootfs-overlay/ is a plain overlay onto the image's root filesystem:
# rootfs-overlay/etc/rc.d/installer.in -> build/etc/rc.d/installer. The install
# *content* (script) stays pluggable (on the config-2 volume); this only
# wires the generic "run install if a script is present" hook.

usage() {
    cat <<EOF
$0: [-b builddir] [-o overlaydir] [-h]
Overlay rootfs-overlay/ files into the image world (build/).
EOF
}

BUILDDIR=""
OVERLAY="rootfs-overlay"

while getopts ":hb:o:" opt; do
    case $opt in
        h ) usage; exit 0 ;;
        b ) BUILDDIR=$OPTARG ;;
        o ) OVERLAY=$OPTARG ;;
        ? ) echo "[ERROR]: Invalid option: -${OPTARG}" >&2; usage; exit 1 ;;
    esac
done
shift $((OPTIND-1))

[ -z "$BUILDDIR" ] && { echo "[ERROR]: -b builddir required" >&2; usage; exit 1; }
BUILDDIR="$(cd "$BUILDDIR" && pwd)"
OVERLAY="$(cd "$OVERLAY" && pwd)"

# Copy the rootfs-overlay/ tree into the world, dropping the .in suffix
# (substitution placeholders reserved for future use; none today).
# shellcheck disable=SC2044
for f in $(cd "$OVERLAY" && find . -type f -name '*.in'); do
    src="$OVERLAY/$f"
    dst="$BUILDDIR/${f#./}"
    dst="${dst%.in}"
    mkdir -p "$(dirname "$dst")"
    cp "$src" "$dst"
    # rc.d scripts are 555; other files keep their mode.
    case "$dst" in
        */etc/rc.d/*) chmod 555 "$dst" ;;
    esac
    echo "[04-installer] overlay ${f#./} -> ${dst#"$BUILDDIR"/}"
done

# Enable the installer entrypoint (runs on firstboot; KEYWORD: firstboot).
if [ ! -f "$BUILDDIR/etc/rc.conf" ]; then
    : > "$BUILDDIR/etc/rc.conf"
fi
grep -q '^installer_enable=' "$BUILDDIR/etc/rc.conf" 2>/dev/null || \
    echo 'installer_enable="YES"' >> "$BUILDDIR/etc/rc.conf"

echo "[04-installer] overlay applied; installer_enable=YES in $BUILDDIR/etc/rc.conf"

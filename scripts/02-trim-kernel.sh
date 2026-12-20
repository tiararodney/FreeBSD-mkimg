#!/usr/bin/env sh

usage() {
    cat <<EOF
$0: [-b builddir] [-k "mod1 mod2 ..."] [-h]
Trim boot/kernel modules to a keep-list (space/newline-separated glob patterns).
EOF
}

KERNEL_MODULES=""
BUILDDIR=""

while getopts ":hb:k:" opt; do
    case $opt in
        h ) usage; exit 0 ;;
        b ) BUILDDIR=$OPTARG ;;
        k ) KERNEL_MODULES=$OPTARG ;;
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

if [ -z "$KERNEL_MODULES" ]; then
    echo "[ERROR]: -k \"mod1 mod2 ...\" required" >&2
    usage
    exit 1
fi

BUILDDIR="$(cd "$BUILDDIR" && pwd)"
KERN="$BUILDDIR"/boot/kernel

keep_match() {
    name="$1"
    for pat in $KERNEL_MODULES; do
        case "$name" in
            $pat) return 0 ;;
        esac
    done
    return 1
}

cd "$KERN" || exit 1
chflags -R noschg "$KERN" 2>/dev/null
for f in *.ko; do
    base="${f%.ko}"
    if ! keep_match "$base"; then
        rm -f "$f"
    fi
done

echo "[02-trim-kernel] done. Remaining in $KERN:"
ls "$KERN"/*.ko 2>/dev/null | wc -l
du -sh "$KERN"

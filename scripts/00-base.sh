#!/usr/bin/env sh

# Build-time world install into BUILDDIR.
#
# Package source is implicit from the args (the Makefile decides, driven by
# PKG_SOURCE): if -r (remote repo URL) is given, packages are fetched from
# remote; otherwise the offline repo under -m (the mounted disc1 ISO) is used.
#
# Caching: when fetching from remote, pass -c cachedir. All package downloads go
# into the cache (PKG_CACHEDIR), NOT the system-wide /var/cache/pkg, so nothing
# pollutes the host. The cache is populated once and reused across builds. It is
# assembled by configure as .cache/FreeBSD-<major>:<arch>/freebsd-packages/offline.

usage() {
    cat <<EOF
$0: [-b builddir] [-m isomountpoint] [-r repo_url] [-c cachedir] [-p packages] [-h]
  -b  build dir (world is installed here)
  -m  ISO mountpoint: offline pkg repo at usr/freebsd-packages/offline (used if no -r)
  -r  remote pkgbase repo URL (e.g. https://pkg.freebsd.org/FreeBSD:15:amd64/base_release_2)
  -c  package cache dir (remote only): download-once, reused across builds
  -p  space-separated package list to install (default: the base world set)
Exactly one source is implied: -r fetches remote; without -r, -m's offline repo.
EOF
}

BUILDDIR=""
BASEDIR=""
REPO_URL=""
CACHEDIR=""
PACKAGES="FreeBSD-set-minimal FreeBSD-kernel-generic FreeBSD-bsdinstall FreeBSD-bsdconfig FreeBSD-ssh"

while getopts ":hb:m:r:c:p:" opt; do
    case $opt in
        h ) usage; exit 0 ;;
        b ) BUILDDIR=$OPTARG ;;
        m ) BASEDIR=$OPTARG ;;
        r ) REPO_URL=$OPTARG ;;
        c ) CACHEDIR=$OPTARG ;;
        p ) PACKAGES=$OPTARG ;;
        ? ) echo "[ERROR]: Invalid option: -${OPTARG}" >&2; usage; exit 1 ;;
    esac
done
shift $((OPTIND-1))

[ -z "$BUILDDIR" ] && { echo "[ERROR]: -b builddir required" >&2; usage; exit 1; }
mkdir -p "$BUILDDIR"
BUILDDIR="$(cd "$BUILDDIR" && pwd)"

TMPCONF="$(mktemp -d)"
trap 'rm -rf "$TMPCONF"' EXIT

if [ -n "$REPO_URL" ]; then
    echo "[00-base] source=remote ($REPO_URL) installing world into $BUILDDIR"
    cat > "$TMPCONF/FreeBSD-base.conf" <<EOF
FreeBSD-base: {
  url: "$REPO_URL",
  enabled: yes
}
EOF
else
    # Offline: install from the mounted ISO's offline pkg repo.
    [ -z "$BASEDIR" ] && { echo "[ERROR]: need -r repo_url or -m isomountpoint" >&2; usage; exit 1; }
    BASEDIR="$(cd "$BASEDIR" && pwd)"
    OFFLINE="$BASEDIR"/usr/freebsd-packages/offline
    [ -d "$OFFLINE" ] || { echo "[ERROR]: no offline pkg repo at $OFFLINE" >&2; exit 1; }
    echo "[00-base] source=iso ($OFFLINE) installing world into $BUILDDIR"
    cat > "$TMPCONF/FreeBSD-base.conf" <<EOF
FreeBSD-base: {
  url: "file://$OFFLINE",
  enabled: yes
}
EOF
fi

# Point pkg's download cache at the project cache (not the system-wide
# /var/cache/pkg) so nothing is written outside the project. Only for remote;
# the ISO path reads local files and needs no cache.
if [ -n "$CACHEDIR" ]; then
    mkdir -p "$CACHEDIR"
    CACHEDIR="$(cd "$CACHEDIR" && pwd)"
    echo "[00-base] package cache: $CACHEDIR"
    PKG_CACHEDIR="$CACHEDIR"
    export PKG_CACHEDIR
fi

IGNORE_OSVERSION=yes \
pkg -r "$BUILDDIR" \
    -R "$TMPCONF" \
    install -y $PACKAGES

exit $?

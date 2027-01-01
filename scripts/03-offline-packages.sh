#!/usr/bin/env sh

# Assemble the OFFLINE package repo carried in the installer image, so a target
# install can run with no network. Collects the .pkg files for OFFLINE_PACKAGES
# (with their deps) into $BUILDDIR/usr/freebsd-packages/offline/ (the layout
# bsdinstall's pkgbase step reads via BSDINSTALL_PKG_REPOS_DIR; see
# examples/install.sh.sample).
#
# Package source is implicit from the args (the Makefile decides, driven by
# PKG_SOURCE): -r fetches from a remote pkgbase repo; -m copies from the offline
# repo already on the mounted disc1 ISO.
#
# Caching: when fetching from remote, pass -c cachedir. Downloads go into the
# cache (PKG_CACHEDIR), NOT the system-wide /var/cache/pkg, so nothing pollutes
# the host. The cache is populated once and reused across builds. Assembled by
# configure as .cache/FreeBSD-<major>:<arch>/freebsd-packages/offline.

usage() {
    cat <<EOF
$0: [-b builddir] [-m isomountpoint] [-r repo_url] [-c cachedir] [-p packages] [-h]
  -b  build dir (offline repo assembled under build/usr/freebsd-packages/offline)
  -m  ISO mountpoint: source offline pkg repo at usr/freebsd-packages/offline (used if no -r)
  -r  remote pkgbase repo URL (e.g. https://pkg.freebsd.org/FreeBSD:15:amd64/base_release_2)
  -c  package cache dir (remote only): download-once, reused across builds
  -p  space-separated package list to make available offline (with their deps)
EOF
}

BUILDDIR=""
BASEDIR=""
REPO_URL=""
CACHEDIR=""
PACKAGES=""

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
# An empty package list means "no offline repo" (an online install that
# fetches at install time). Skip staging entirely: no usr/freebsd-packages
# is baked into the image.
if [ -z "$PACKAGES" ]; then
    echo "[03-offline] no packages requested; skipping offline repo staging"
    exit 0
fi
mkdir -p "$BUILDDIR"
BUILDDIR="$(cd "$BUILDDIR" && pwd)"
DEST="$BUILDDIR/usr/freebsd-packages/offline"
mkdir -p "$DEST"

TMPCONF="$(mktemp -d)"
trap 'rm -rf "$TMPCONF"' EXIT

# Normalize pkg's fetched filename (name~hash.pkg -> name-version.pkg) and copy
# into $DEST. pkg fetch -o stores under <dir>/Hashed/ or <dir>/All/; the ISO's
# offline repo has .pkg files flat in the dir. Handle all three.
stage_pkg_files() {
    src="$1"; dst="$2"
    _n=0
    for f in "$src"/Hashed/*.pkg "$src"/All/*.pkg "$src"/*.pkg; do
        [ -f "$f" ] || continue
        base=$(basename "$f" | sed 's/~[^.]*\.pkg$/.pkg/')
        cp "$f" "$dst/$base" && _n=$((_n+1))
    done
    echo "$_n"
}

if [ -n "$REPO_URL" ]; then
    echo "[03-offline] source=remote ($REPO_URL) fetching offline set"
    cat > "$TMPCONF/FreeBSD-base.conf" <<EOF
FreeBSD-base: {
  url: "$REPO_URL",
  enabled: yes
}
EOF
    # Keep downloads in the project cache (not /var/cache/pkg).
    if [ -n "$CACHEDIR" ]; then
        mkdir -p "$CACHEDIR"; CACHEDIR="$(cd "$CACHEDIR" && pwd)"
        PKG_CACHEDIR="$CACHEDIR"; export PKG_CACHEDIR
        echo "[03-offline] package cache: $CACHEDIR"
    fi
    # pkg fetch -o drops the set (with deps) into <CACHEDIR or staging>/Hashed.
    FETCHDIR="${CACHEDIR:-$TMPCONF/fetched}"
    mkdir -p "$FETCHDIR"
    IGNORE_OSVERSION=yes \
    pkg -R "$TMPCONF" fetch -y -d -o "$FETCHDIR" $PACKAGES || {
        echo "[03-offline] ERROR: pkg fetch failed" >&2; exit 1
    }
    _n=$(stage_pkg_files "$FETCHDIR" "$DEST")
    echo "[03-offline] staged $_n packages into $DEST"
else
    [ -z "$BASEDIR" ] && { echo "[ERROR]: need -r repo_url or -m isomountpoint" >&2; usage; exit 1; }
    BASEDIR="$(cd "$BASEDIR" && pwd)"
    OFFLINE="$BASEDIR/usr/freebsd-packages/offline"
    [ -d "$OFFLINE" ] || { echo "[ERROR]: no offline pkg repo at $OFFLINE" >&2; exit 1; }
    echo "[03-offline] source=iso ($OFFLINE) resolving offline set"
    cat > "$TMPCONF/FreeBSD-base.conf" <<EOF
FreeBSD-base: {
  url: "file://$OFFLINE",
  enabled: yes
}
EOF
    # Resolve the dependency set for $PACKAGES (not the whole repo) and stage
    # just those .pkg files. pkg fetch -d resolves deps from the ISO's offline
    # repo into a staging dir.
    if [ -n "$CACHEDIR" ]; then
        mkdir -p "$CACHEDIR"; CACHEDIR="$(cd "$CACHEDIR" && pwd)"
        PKG_CACHEDIR="$CACHEDIR"; export PKG_CACHEDIR
    fi
    FETCHDIR="${CACHEDIR:-$TMPCONF/fetched}"
    mkdir -p "$FETCHDIR"
    IGNORE_OSVERSION=yes \
    pkg -R "$TMPCONF" fetch -y -d -o "$FETCHDIR" $PACKAGES || {
        echo "[03-offline] ERROR: pkg fetch from ISO repo failed" >&2; exit 1
    }
    _n=$(stage_pkg_files "$FETCHDIR" "$DEST")
    echo "[03-offline] staged $_n packages into $DEST"
fi

# Build a matching repo index (meta/meta.conf) so $DEST is a valid, self-consistent
# pkg repo (pkg can resolve deps + install offline from it). Without this, pkg
# reports "has no meta file" / "Unable to update repository".
echo "[03-offline] building repo index (pkg repo)"
pkg repo "$DEST" >/dev/null 2>&1 || {
    echo "[03-offline] WARN: pkg repo failed; offline install may not resolve deps" >&2
}

echo "[03-offline] done: $(ls "$DEST"/*.pkg 2>/dev/null | wc -l) packages in $DEST"
du -sh "$DEST" | awk '{print "[03-offline] size:", $1}'
exit 0

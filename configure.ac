AC_INIT([freebsd-installer-bootstrap],[0.1])

# ---------------------------------------------------------------------------
# Single input: the ISO (or ISO.xz) URL to build from. Everything else is
# derived from its name:
#   FreeBSD-<version>-RELEASE-<arch>-disc1.iso[.xz]  ->  version, arch
#     e.g. FreeBSD-15.2-RELEASE-amd64-disc1.iso      ->  15.2, amd64
# Derived:
#   pkg repo   : https://pkg.freebsd.org/FreeBSD:<major>:<arch>/base_release_<minor>
#   checksum   : <iso dir>/CHECKSUM.SHA256-FreeBSD-<version>-RELEASE-<arch>
# If the URL ends in .xz, the ISO is decompressed after fetching.
# ---------------------------------------------------------------------------
AC_ARG_VAR([ISO_URL],[URL of the FreeBSD install ISO (.iso or .iso.xz)])
AC_ARG_WITH([iso-from-url],
    [AS_HELP_STRING([--with-iso-from-url=URL],
        [FreeBSD install ISO URL, .iso or .iso.xz (default: a recent disc1 image)])],
    [ISO_URL="$withval"])

# Default to a FreeBSD disc1 image when no URL is given. Both .iso and .iso.xz
# work: the build auto-detects .xz and decompresses it. Override with
# --with-iso-from-url or ISO_URL.
AS_IF([test -z "$ISO_URL"],
    [ISO_URL="https://download.freebsd.org/releases/ISO-IMAGES/15.2/FreeBSD-15.2-RELEASE-amd64-disc1.iso"
     AC_MSG_NOTICE([no ISO URL given; defaulting to a recent disc1 image])])

AC_MSG_NOTICE([ISO URL:    $ISO_URL])

# --- required build tools -------------------------------------------------
# The pipeline (scripts/ + Makefile) needs these programs. Check for them up
# front and report every missing one at once, rather than failing partway
# through a build. Base POSIX tools (sh, sed, awk, grep, dd, tar, mount) are
# assumed present on a FreeBSD host; these are the build-specific ones.
AC_MSG_CHECKING([for required build tools])
missing_tools=""
for tool in pkg makefs mkimg mdconfig newfs_msdos fetch xz sha256sum gpart fsck; do
    AS_IF([command -v "$tool" >/dev/null 2>&1], [],
        [missing_tools="$missing_tools $tool"])
done
AS_IF([test -z "$missing_tools"],
    [AC_MSG_RESULT([all found])],
    [AC_MSG_RESULT([missing:$missing_tools])
     AC_MSG_ERROR([missing required tools:$missing_tools. Install them (pkg install <name>) and re-run configure.])])

# Base directory the ISO is fetched from (used for the checksum file).
ISO_URL_DIR=$(dirname "$ISO_URL")
ISO_BASENAME=$(basename "$ISO_URL")

# Parse version + arch from the ISO name (e.g. FreeBSD-15.2-RELEASE-amd64-disc1.iso.xz
# -> version 15.2, arch amd64). Field-based on '-' to avoid regex-quoting issues.
ISO_VERSION=$(echo "$ISO_BASENAME" | cut -d- -f2)
ISO_ARCH=$(echo "$ISO_BASENAME" | cut -d- -f4 | cut -d. -f1)
AS_IF([test -z "$ISO_VERSION" -o -z "$ISO_ARCH"],
    [AC_MSG_ERROR([cannot parse version/arch from ISO name: $ISO_BASENAME])])

# Major/minor for the pkg repo path (e.g. 15.2 -> major 15, minor 2).
ISO_MAJOR=$(echo "$ISO_VERSION" | cut -d. -f1)
ISO_MINOR=$(echo "$ISO_VERSION" | cut -d. -f2)

AC_MSG_NOTICE([version:    $ISO_VERSION  (major $ISO_MAJOR, minor $ISO_MINOR)  arch: $ISO_ARCH])

# Derived URLs.
PKG_REPO_URL="https://pkg.freebsd.org/FreeBSD:$ISO_MAJOR:$ISO_ARCH/base_release_$ISO_MINOR"
CHECKSUM_URL="$ISO_URL_DIR/CHECKSUM.SHA256-FreeBSD-$ISO_VERSION-RELEASE-$ISO_ARCH"

AC_MSG_NOTICE([pkg repo:   $PKG_REPO_URL])
AC_MSG_NOTICE([checksum:   $CHECKSUM_URL])

AC_SUBST([ISO_URL])
AC_SUBST([PKG_REPO_URL])
AC_SUBST([CHECKSUM_URL])
AC_SUBST([ISO_VERSION])
AC_SUBST([ISO_ARCH])

# --- cache + build + dist layout -----------------------------------------
# Each target is identified by version + arch, colon-free so it is a clean
# filesystem name (a ':' would also break mkimg(8), which uses ':' as its
# partition-spec separator). One checkout can build several targets side by
# side without the trees colliding.
#
#   build/FreeBSD-<ver>-<arch>/   all intermediates: the world, rootfs/,
#                                 bootblocks/, root.fs
#   dist/FreeBSD-<ver>-<arch>.img the single output image
#   .cache/FreeBSD-<ver>-<arch>/  fetched packages and ISO
ARCH_TAG="FreeBSD-$ISO_VERSION-$ISO_ARCH"

set -a
CACHEDIR=$(pwd)/.cache
ROOTFS_OVERLAY_BASEDIR=./rootfs-overlay
BUILDDIR=./build/$ARCH_TAG
DISTDIR=./dist
IMAGENAME=$ARCH_TAG.img
set +a

CACHEDIR=$(echo $CACHEDIR | sed "s|^$(pwd)|.|")
# Create the layout. The build runs as root and may create these too; do not
# fail configure when the tree is already root-owned and we cannot mkdir here.
mkdir -p "$CACHEDIR" 2>/dev/null || :
mkdir -p "$BUILDDIR" 2>/dev/null || :
mkdir -p "$DISTDIR" 2>/dev/null || :
AS_IF([test ! -d "$BUILDDIR" -o ! -d "$DISTDIR"],
    [AC_MSG_WARN([could not create $BUILDDIR / $DISTDIR (root-owned tree?); the build will create them])])

CISO_PATH="$CACHEDIR/$ISO_BASENAME"
# If the URL is .xz, the decompressed ISO is the working file.
case "$ISO_BASENAME" in
  *.xz) ISO_PATH="$(echo "$CISO_PATH" | sed 's|\.xz$||')"; COMPRESSED=yes ;;
  *)    ISO_PATH="$CISO_PATH"; COMPRESSED=no ;;
esac

CHECKSUM_PATH="$CACHEDIR/$(basename "$CHECKSUM_URL")"
ISO_MOUNTPOINT="./data/$(basename "$ISO_PATH")"
mkdir -p "$ISO_MOUNTPOINT"

# Offline package cache: remote-fetched packages land here so both 00-base.sh
# (installer world) and 03-offline-packages.sh (target offline repo) can reuse
# them across builds without re-fetching. Namespaced by repo arch/version.
PKG_CACHE_DIR="$CACHEDIR/$ARCH_TAG/freebsd-packages/offline"
mkdir -p "$PKG_CACHE_DIR"

AC_SUBST([BUILDDIR])
AC_SUBST([DISTDIR])
AC_SUBST([IMAGENAME])
AC_SUBST([ROOTFS_OVERLAY_BASEDIR])
AC_SUBST([ISO_MOUNTPOINT])
AC_SUBST([PKG_CACHE_DIR])

# --- fetch / decompress / checksum / attach / mount ------------------------
AC_DEFUN([ISO_DOWNLOAD], [
    AC_MSG_CHECKING([for $ISO_PATH])
    AS_IF([test -f "$ISO_PATH"], [AC_MSG_RESULT([exists])], [
        AC_MSG_RESULT([doesn't exist])
        AC_MSG_CHECKING([for $CISO_PATH])
        AS_IF([test -f "$CISO_PATH"], [AC_MSG_RESULT([exists])], [
            AC_MSG_RESULT([doesn't exist])
            AC_MSG_NOTICE([fetching $ISO_URL])
            (cd "$CACHEDIR" && fetch "$ISO_URL")
        ])
        AS_IF([test "$COMPRESSED" = yes], [
            AC_MSG_NOTICE([decompressing $CISO_PATH...])
            (cd "$CACHEDIR" && xz -dk "$(basename "$CISO_PATH")")
        ])
    ])
])

AC_DEFUN([ISO_CHECKSUM], [
    AC_MSG_CHECKING([for $CHECKSUM_PATH])
    AS_IF([test -f "$CHECKSUM_PATH"], [AC_MSG_RESULT([exists])], [
        AC_MSG_RESULT([doesn't exist])
        AC_MSG_NOTICE([fetching $CHECKSUM_URL...])
        (cd "$CACHEDIR" && fetch "$CHECKSUM_URL")
    ])
    AC_MSG_NOTICE([checking checksum...])
    (cd "$CACHEDIR" && sha256sum -c "$(basename "$CHECKSUM_PATH")" --ignore-missing)
    AS_IF([test $? -ne 0], [AC_MSG_ERROR([invalid checksums.])])
])

AC_DEFUN([ISO_MD_ATTACHMENT], [
    AC_MSG_CHECKING([memory disk attachment of $ISO_PATH])
    AS_IF([match=$(sudo mdconfig -lv | grep -F "$(cd "$(dirname "$ISO_PATH")" && pwd)/$(basename "$ISO_PATH")")], [
        mddev=/dev/"$(echo "$match" | awk '{print [$]1}')"
        AC_MSG_RESULT([$mddev])
    ], [
        AC_MSG_RESULT([not attached])
        ISO_DOWNLOAD
        ISO_CHECKSUM
        AS_ECHO_N([$as_me:\ attaching $ISO_PATH\ to\ memory\ disk...\ ]) >&AS_MESSAGE_FD
        mddev=/dev/"$(sudo mdconfig -a -t vnode -f "$ISO_PATH")"
        AC_MSG_RESULT([$mddev])
    ])
    ISO_MOUNT
])

AC_DEFUN([ISO_MOUNT], [
    AC_MSG_CHECKING([memory disk $mddev mount to $ISO_MOUNTPOINT/])
    AS_IF([test "$(sudo mount | grep -F "$mddev" | awk '{print [$]3}')" = "$(cd "$(dirname "$ISO_MOUNTPOINT")" && pwd)/$(basename "$ISO_MOUNTPOINT")"], [
        AC_MSG_RESULT([mounted])
    ], [
        AC_MSG_RESULT([not mounted])
        AC_MSG_NOTICE([mounting memory disk $mddev])
        sudo mount_cd9660 "$mddev" "$ISO_MOUNTPOINT"
    ])
])

ISO_MD_ATTACHMENT

AC_CONFIG_FILES([Makefile .env])
AC_OUTPUT()

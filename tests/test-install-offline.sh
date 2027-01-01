#!/bin/sh
# test-install-offline.sh -- THROWAWAY, HERMETIC end-to-end install test (uses
# the "vmtest" VM, destroyed on exit; does NOT touch any other VM).
#
# Unlike test-install.sh, this needs NO network: the installer image carries the
# offline pkg repo (build with: sudo make diskimage, which runs 03-offline-packages),
# and examples/install.sh.offline points pkgbase at it. So the install runs entirely
# from local packages -- faster and deterministic (no tap/bridge, no pkg.freebsd.org).
#
# Boots: installer image + config-2 (install.sh.offline) + empty target + HDA audio.
# No virtio-net at all.
#
# Expected: hear "started" beep, the offline install runs from the image's local
# repo, then the "success" beep and a reboot into the installed target.
#
# Prerequisite: dist/vm.img must contain usr/freebsd-packages/offline (built by
# the offline-packages step). Verify with:
#   sudo mdconfig -a -t vnode -f dist/root.fs -u 8; sudo mount /dev/md8 /m
#   ls /m/usr/freebsd-packages/offline | wc -l   # expect > 0
#
# Usage:
#   sudo sh scripts/test-install-offline.sh        # timed run + report
#   sudo sh scripts/test-install-offline.sh -k     # keep vmtest up (console)
#
set -e

cd "$(dirname "$0")/.."

VM=vmtest
# Locate the installer image: IMAGENAME from .env, else the first dist/*.img.
IMAGENAME="$(sed -n "s/^IMAGENAME=//p" .env 2>/dev/null | head -1 | tr -d "\"'")"
if [ -n "$IMAGENAME" ] && [ -f "dist/$IMAGENAME" ]; then
	IMG="dist/$IMAGENAME"
else
	IMG="$(ls dist/*.img 2>/dev/null | head -1)"
fi
[ -n "$IMG" ] && [ -f "$IMG" ] || { echo "no installer image in dist/; run: sudo make diskimage" >&2; exit 66; }
echo "    image: $IMG"
CFG=/tmp/config-2.img
TGT=/tmp/target.img
DSP=/dev/dsp0
SER=/tmp/vmtest-serial.log

cleanup() {
	sudo bhyvectl --destroy --vm="$VM" 2>/dev/null || :
	sudo umount /tmp/cfgmnt 2>/dev/null || :
	sudo mdconfig -d -u 9 2>/dev/null || :
}
[ "$1" = "-k" ] || trap cleanup EXIT INT TERM
# Tear down only our own throwaway $VM. Never pkill bhyve: that would
# kill every VM on the host, including ones we do not own.
cleanup

# --- config-2 volume: VFAT labeled config-2, carrying the OFFLINE install.sh ---
echo "==> building config-2 volume with install.sh.offline"
dd if=/dev/zero of="$CFG" bs=1m count=32 2>/dev/null
sudo newfs_msdos -L config-2 "$CFG" >/dev/null 2>&1
sudo mdconfig -a -t vnode -f "$CFG" -u 9
sudo mkdir -p /tmp/cfgmnt
sudo mount -t msdosfs /dev/md9 /tmp/cfgmnt
sudo cp examples/install.sh.offline /tmp/cfgmnt/install.sh
sudo umount /tmp/cfgmnt
sudo mdconfig -d -u 9

# --- throwaway target disk ---
echo "==> building throwaway target disk (4G)"
dd if=/dev/zero of="$TGT" bs=1m count=4096 2>/dev/null

# --- boot: installer + config-2 + target + HDA audio. NO network. ---
echo "==> booting OFFLINE (listen for: started beep -> install -> success beep + reboot)"
echo "    serial log -> $SER"
sudo bhyveload -m 1024M -d "$IMG" "$VM" >/tmp/bl.log 2>&1
_bl=$?
[ $_bl -ne 0 ] && { echo "bhyveload failed (rc=$_bl):"; cat /tmp/bl.log; exit 1; }

BUCK="-s 0:0,hostbridge -s 1:0,lpc"
DEVS="-s 2:0,virtio-blk,$IMG -s 3:0,virtio-blk,$CFG -s 4:0,virtio-blk,$TGT \
	-s 5:0,hda,play=$DSP"

if [ "$1" = "-k" ]; then
	sudo bhyve -c 2 -m 1024M -H -A -P $BUCK $DEVS -l com1,stdio "$VM"
	exit 0
fi

# Timed run: capture serial. Offline install is faster (no network fetch).
( timeout 300 sudo bhyve -c 2 -m 1024M -H -A -P $BUCK $DEVS -l com1,stdio "$VM" > "$SER" 2>&1 ) &
sleep 310

# --- report ---
echo "==> install activity:"
grep -aniE "installer:|running pluggable|install.sh.offline|offline source|post-install|Installation Completed|beep|on 'oss'|install failed|pkgbase" "$SER" | head -30
if grep -aq "Installation Completed" "$SER"; then
	echo "==> PASS: offline install completed (you should have heard started + success beeps)"
elif grep -aq "install failed" "$SER"; then
	echo "==> FAIL: install failed (failure beep); see $SER"
else
	echo "==> INCOMPLETE (timed out?); see $SER"
fi
echo "==> full serial log: $SER"
echo "==> done (VM destroyed)"

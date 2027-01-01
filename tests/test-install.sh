#!/bin/sh
# test-install.sh -- THROWAWAY end-to-end install test (uses the "vmtest" VM,
# destroyed on exit; does NOT touch any other VM).
#
# Boots the installer image and runs a real minimal install from a config-2
# volume onto a throwaway target disk, with:
#   - config-2 volume (VFAT, label config-2) carrying install.sh.test
#   - target disk (empty, partitioned + installed by bsdinstall)
#   - tap+bridge network (so pkgbase can reach pkg.freebsd.org). NOTE: bhyve's
#     slirp backend does NOT work here (dead DHCP + a vtnet ioctl hang); use a
#     dedicated tap on a NAT'd bridge instead:
#       sudo ifconfig tap2 create; sudo ifconfig bridge0 addm tap2
#     (install.sh.test brings the net up on 10.10.10.15/24 via 10.10.10.1,
#     DNS 1.1.1.1 -- adjust both for your bridge subnet.)
#   - HDA audio (so the started/success beeps are audible)
#
# Expected: hear "started" beep, the install runs, then the "success" beep and
# a reboot into the installed target. (A failure beeps "failure" instead.)
#
# Usage:
#   sudo sh scripts/test-install.sh           # timed run + report
#   sudo sh scripts/test-install.sh -k        # keep vmtest up (console)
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

# --- config-2 volume: VFAT labeled config-2, carrying the test install.sh ---
echo "==> building config-2 volume with install.sh.test"
dd if=/dev/zero of="$CFG" bs=1m count=32 2>/dev/null
sudo newfs_msdos -L config-2 "$CFG" >/dev/null 2>&1
sudo mdconfig -a -t vnode -f "$CFG" -u 9
sudo mkdir -p /tmp/cfgmnt
sudo mount -t msdosfs /dev/md9 /tmp/cfgmnt
sudo cp examples/install.sh.test /tmp/cfgmnt/install.sh
sudo umount /tmp/cfgmnt
sudo mdconfig -d -u 9

# --- throwaway target disk (empty; bsdinstall partitions + installs onto it) ---
echo "==> building throwaway target disk (4G)"
dd if=/dev/zero of="$TGT" bs=1m count=4096 2>/dev/null

# --- boot: installer + config-2 + target + tap bridge + HDA audio ---
echo "==> booting (listen for: started beep -> install -> success beep + reboot)"
echo "    serial log -> $SER"
echo "    (net backend: tap=${TAP:-tap2} -- create it + addm bridge0 first)"
sudo bhyveload -m 1024M -d "$IMG" "$VM" >/tmp/bl.log 2>&1 &
sleep 15

BUCK="-s 0:0,hostbridge -s 1:0,lpc"
DEVS="-s 2:0,virtio-blk,$IMG -s 3:0,virtio-blk,$CFG -s 4:0,virtio-blk,$TGT \
	-s 5:0,virtio-net,${TAP:-tap2} -s 6:0,hda,play=$DSP"

if [ "$1" = "-k" ]; then
	sudo bhyve -c 2 -m 1024M -H -A -P $BUCK $DEVS -l com1,stdio "$VM"
	exit 0
fi

# Timed run: capture serial; the install is slower (pkgbase fetch + install).
( timeout 480 sudo bhyve -c 2 -m 1024M -H -A -P $BUCK $DEVS -l com1,stdio "$VM" > "$SER" 2>&1 ) &
sleep 490

# --- report ---
echo "==> install activity:"
grep -aniE "installer:|running pluggable|post-install|Installation Completed|beep|on 'oss'|nothing to install|failed to mount|install failed" "$SER" | head -30
if grep -aq "Installation Completed" "$SER"; then
	echo "==> PASS: install completed (you should have heard started + success beeps)"
elif grep -aq "install failed" "$SER"; then
	echo "==> FAIL: install failed (failure beep); see $SER"
else
	echo "==> INCOMPLETE (timed out?); see $SER"
fi
echo "==> full serial log: $SER"
echo "==> done (VM destroyed)"

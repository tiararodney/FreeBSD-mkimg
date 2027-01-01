#!/bin/sh
# test-boot-target.sh -- THROWAWAY end-to-end install + TARGET-BOOT test.
# Uses the "vmtest" VM (destroyed on exit; does NOT touch any other VM).
#
# Phase 1: offline install from the installer image onto a throwaway target
#          (same as test-install-offline.sh).
# Phase 2: boot the INSTALLED TARGET (with config-2 still attached) and watch
#          nuageinit provision on firstboot (the /firstboot sentinel + config-2
#          volume drive it).
#
# This is the last-mile verification: the installed target boots and nuageinit
# runs on its first boot. Audio (HDA) is wired for the installer beeps; the
# target boot itself is headless (serial only).
#
# Usage:
#   sudo sh scripts/test-boot-target.sh          # timed run + report
#   sudo sh scripts/test-boot-target.sh -k       # keep the TARGET up (console)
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
TSER=/tmp/vmtest-target-serial.log

cleanup() {
	sudo bhyvectl --destroy --vm="$VM" 2>/dev/null || :
	sudo umount /tmp/cfgmnt 2>/dev/null || :
	sudo mdconfig -d -u 9 2>/dev/null || :
}
[ "$1" = "-k" ] || trap cleanup EXIT INT TERM
# Tear down only our own throwaway $VM. Never pkill bhyve: that would
# kill every VM on the host, including ones we do not own.
cleanup

# --- config-2 volume (VFAT, label config-2) ---
# Carries BOTH pluggable payloads:
#   install.sh                  -> the bsdinstall install script (phase 1)
#   openstack/latest/*          -> nuageinit provisioning metadata (phase 2 firstboot)
# The user_data writes a marker file so we can witness nuageinit actually run it.
echo "==> [1/2] building config-2 volume (install.sh + openstack/latest)"
dd if=/dev/zero of="$CFG" bs=1m count=32 2>/dev/null
sudo newfs_msdos -L config-2 "$CFG" >/dev/null 2>&1
sudo mdconfig -a -t vnode -f "$CFG" -u 9
sudo mkdir -p /tmp/cfgmnt
sudo mount -t msdosfs /dev/md9 /tmp/cfgmnt
sudo cp examples/install.sh.offline /tmp/cfgmnt/install.sh
# nuageinit firstboot provisioning payload (openstack cloud-init style):
sudo mkdir -p /tmp/cfgmnt/openstack/latest
cat <<'UD' | sudo tee /tmp/cfgmnt/openstack/latest/meta_data.json >/dev/null
{"uuid": "00000000-0000-0000-0000-000000000001", "hostname": "nuage-test"}
UD
cat <<'UD' | sudo tee /tmp/cfgmnt/openstack/latest/user_data >/dev/null
#!/bin/sh
# nuageinit user-data: run on firstboot to provision the target.
echo "nuageinit-provisioned $(date)" > /root/nuageinit-provisioned
UD
sudo chmod +x /tmp/cfgmnt/openstack/latest/user_data
sudo umount /tmp/cfgmnt
sudo mdconfig -d -u 9

# --- throwaway target disk ---
echo "==> [1/2] building throwaway target disk (4G)"
dd if=/dev/zero of="$TGT" bs=1m count=4096 2>/dev/null

# --- Phase 1: boot the INSTALLER + config-2 + target (offline install) ---
echo "==> [1/2] OFFLINE INSTALL (listen: started beep -> success + goodbye beeps -> poweroff)"
sudo bhyveload -m 1024M -d "$IMG" "$VM" >/tmp/bl.log 2>&1
_bl=$?
[ $_bl -ne 0 ] && { echo "bhyveload failed (rc=$_bl):"; cat /tmp/bl.log; exit 1; }


BUCK="-s 0:0,hostbridge -s 1:0,lpc"
DEVS="-s 2:0,virtio-blk,$IMG -s 3:0,virtio-blk,$CFG -s 4:0,virtio-blk,$TGT \
	-s 5:0,hda,play=$DSP"

if [ "$1" = "-k" ]; then
	echo "    (-k: after the install powers off, re-run without -k to boot the target)"
	sudo bhyve -c 2 -m 1024M -H -A -P $BUCK $DEVS -l com1,stdio "$VM"
	exit 0
fi

( timeout 240 sudo bhyve -c 2 -m 1024M -H -A -P $BUCK $DEVS -l com1,stdio "$VM" > "$SER" 2>&1 ) &
sleep 130

if ! grep -aq "Installation Completed" "$SER"; then
	echo "==> FAIL: install did not complete; see $SER"
	grep -aniE "install failed|post-install|Installation Completed" "$SER" | tail -6
	exit 1
fi
echo "==> install completed (powering off). Waiting for VM to stop..."
# wait for bhyve to exit (clean poweroff)
for _ in $(seq 1 30); do pgrep -q bhyve || break; sleep 2; done
sudo bhyvectl --destroy --vm="$VM" 2>/dev/null || :

# --- Phase 2: boot the INSTALLED TARGET (with config-2 attached for nuageinit) ---
echo "==> [2/2] BOOTING INSTALLED TARGET (watch for nuageinit firstboot)"
echo "    serial log -> $TSER"
sudo bhyvectl --destroy --vm="$VM" 2>/dev/null || :
# Boot the target as the primary disk (vtbd0). config-2 stays attached (vtbd1)
# so nuageinit can read openstack/latest/ on firstboot.
TDEVS="-s 2:0,virtio-blk,$TGT -s 3:0,virtio-blk,$CFG"
# NB: the target needs its boot blocks loaded first (bhyveload), just like the
# installer -- else bhyve errors "no bootrom was configured".
sudo bhyveload -m 1024M -d "$TGT" "$VM" >/tmp/bl2.log 2>&1
_bl=$?
[ $_bl -ne 0 ] && { echo "bhyveload (target) failed (rc=$_bl):"; cat /tmp/bl2.log; exit 1; }
( timeout 180 sudo bhyve -c 2 -m 1024M -H -A -P $BUCK $TDEVS -l com1,stdio "$VM" > "$TSER" 2>&1 ) &
sleep 120

# --- report ---
echo "==> target boot activity:"
grep -aniE "nuageinit|firstboot|mountroot|login:|FreeBSD/amd64|trying to mount root|provision" "$TSER" | tail -20
echo ""
echo "==> checking target disk for the nuageinit provisioning marker:"
sudo umount /tmp/rf 2>/dev/null || :
sudo mkdir -p /tmp/rf
sudo mdconfig -a -t vnode -f /tmp/target.img -u 6 2>/dev/null && {
	sudo fsck -y /dev/md6p2 >/dev/null 2>&1 || :
	if sudo mount /dev/md6p2 /tmp/rf 2>/dev/null; then
		if sudo test -f /tmp/rf/root/nuageinit-provisioned; then
			echo "==> PASS: nuageinit provisioned the target on firstboot:"
			sudo cat /tmp/rf/root/nuageinit-provisioned
		else
			echo "==> no /root/nuageinit-provisioned marker (nuageinit did not run user_data)"
		fi
		sudo umount /tmp/rf
	else
		echo "==> (could not mount target to inspect marker)"
	fi
	sudo mdconfig -d -u 6
}
echo "==> full target serial log: $TSER"
echo "==> done (VM destroyed)"

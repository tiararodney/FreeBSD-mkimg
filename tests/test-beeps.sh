#!/bin/sh
# test-beeps.sh -- build a config-2 volume and boot the installer image in bhyve
# to hear the install-stage beeps (started / success / goodbye / failure).
#
# This is a THROWAWAY test. It uses the VM name "vmtest" and destroys it when
# done. It does NOT touch any other VM. Run it yourself when you're ready.
#
# Usage:
#   sudo sh scripts/test-beeps.sh            # build config-2 + boot + listen
#   sudo sh scripts/test-beeps.sh -k         # keep vmtest alive (for console)
#
set -e

cd "$(dirname "$0")/.."

VM=vmtest                 # throwaway VM name (destroyed on exit)
IMG=dist/vm.img           # the installer image (make diskimage)
CFG=/tmp/config-2.img     # the pluggable config-2 volume we attach
DSP=/dev/dsp0             # host OSS playback device for bhyve HDA audio

# --- clean up any prior run ---
cleanup() {
	sudo bhyvectl --destroy --vm="$VM" 2>/dev/null || :
	sudo umount /tmp/cfgmnt 2>/dev/null || :
	sudo mdconfig -d -u 9 2>/dev/null || :
}
[ "$1" = "-k" ] || trap cleanup EXIT INT TERM
# Tear down only our own throwaway $VM. Never pkill bhyve: that would
# kill every VM on the host, including ones we do not own.
cleanup

# --- build a config-2 volume (VFAT, label config-2) with a trivial install.sh ---
echo "==> building config-2 volume"
dd if=/dev/zero of="$CFG" bs=1m count=32 2>/dev/null
sudo newfs_msdos -L config-2 "$CFG" >/dev/null 2>&1
sudo mdconfig -a -t vnode -f "$CFG" -u 9
sudo mkdir -p /tmp/cfgmnt
sudo mount -t msdosfs /dev/md9 /tmp/cfgmnt
cat > /tmp/install.sh <<'EOF'
#!/bin/sh
# trivial install: succeeds, so beeps started + success + goodbye
PARTITIONS='gpt { efi 260m, freebsd-ufs 20g *, freebsd-swap 4g }'
COMPONENTS="base kernel"
#!/bin/sh
exit 0
EOF
sudo cp /tmp/install.sh /tmp/cfgmnt/install.sh
sudo umount /tmp/cfgmnt
sudo mdconfig -d -u 9

# --- boot: installer image + config-2 disk + HDA audio ---
echo "==> booting $IMG with config-2 + audio (listen for beeps)"
echo "    (serial log -> /tmp/vmtest-serial.log)"
sudo bhyveload -m 512M -d "$IMG" "$VM" >/tmp/bl.log 2>&1 &
sleep 15
if [ "$1" = "-k" ]; then
	# keep the VM up for console inspection
	sudo bhyve -c 1 -m 512M -H -A -P \
		-s 0:0,hostbridge -s 1:0,lpc \
		-s 2:0,virtio-blk,"$IMG" \
		-s 3:0,virtio-blk,"$CFG" \
		-s 4:0,hda,play="$DSP" \
		-l com1,stdio "$VM"
	exit 0
fi
# timed run: capture serial output, then report what the installer did
( timeout 60 sudo bhyve -c 1 -m 512M -H -A -P \
	-s 0:0,hostbridge -s 1:0,lpc \
	-s 2:0,virtio-blk,"$IMG" \
	-s 3:0,virtio-blk,"$CFG" \
	-s 4:0,hda,play="$DSP" \
	-l com1,stdio "$VM" > /tmp/vmtest-serial.log 2>&1 ) &
sleep 63

# --- report: did the installer find config-2 and run the install (beeps)? ---
echo "==> install activity (beeps fire around 'running pluggable install script'):"
grep -aniE "installer:|running pluggable|nothing to install|no install.sh|failed to mount|pcm0|snd_hda" \
	/tmp/vmtest-serial.log | head || true
if grep -aq "running pluggable install script" /tmp/vmtest-serial.log; then
	echo "==> PASS: install ran (you should have heard started + success + goodbye beeps)"
else
	echo "==> NOTE: install did not reach 'running pluggable' -- check output above"
fi
echo "==> full serial log: /tmp/vmtest-serial.log"
echo "==> done (VM destroyed)"

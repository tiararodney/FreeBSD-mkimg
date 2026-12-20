.. _recipe-bhyve:

######################
Run the image in bhyve
######################

This recipe boots the installer image in bhyve. bhyve is the reference
hypervisor here, but the image is portable: the same image runs on
other hypervisors and on real hardware.

Requirements
============

* A built image. See :doc:`build-an-image`.
* bhyve on the host.

Boot for BIOS
=============

Load the boot blocks first. Then run the VM.

.. code-block:: sh

    sudo bhyveload -m 1024M -d dist/FreeBSD-<ver>-<arch>.img vmtest
    sudo bhyve -c 2 -m 1024M -H -A -P \
        -s 0:0,hostbridge -s 1:0,lpc \
        -s 2:0,virtio-blk,dist/FreeBSD-<ver>-<arch>.img \
        -l com1,stdio vmtest

``bhyveload`` loads the BIOS boot blocks. Wait for it to finish before you
run ``bhyve``. If ``bhyve`` runs first, it fails with "no bootrom".

``-H`` makes bhyve exit when the guest halts. Without it, the VM stays
after shutdown.

Boot for UEFI
=============

The UEFI boot is different. Attach the ESP and boot ``BOOTX64.EFI``. The
ESP is in ``build/<id>/bootblocks/``. See :doc:`/reference/pipeline`.

Attach devices
==============

The installer looks for a :doc:`/concepts/config-volume`. Attach it as a
disk. Attach a target disk for the install to use.

For audio, attach the HDA device. See below.

Serial console
==============

The serial console is on ``com1``. The example above sends it to
``stdio``. For an interactive console, run bhyve in a terminal or in
``tmux``.

Audio
=====

The installer beeps at each stage. To hear the beeps, attach the HDA
device backed by the host audio.

.. code-block:: sh

    sudo bhyve ... -s 3:0,hda,play=/dev/dsp0 ...

Use ``beepbox -b oss`` in the hook. The piezo path is silent in a VM. See
``rootfs-overlay/etc/rc.d/installer.in``.

Destroy the VM
==============

When done, destroy the VM.

.. code-block:: sh

    sudo bhyvectl --destroy --vm=vmtest

Do this only for your own throwaway VMs. Do not destroy other VMs.

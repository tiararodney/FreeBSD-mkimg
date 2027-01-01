.. _recipe-bhyve:

######################
Run the image in bhyve
######################

This recipe boots the installer image in bhyve. bhyve is the reference
hypervisor here, but the image is portable: the same image runs on other
hypervisors and on real hardware. The commands below are the real ones the
test harness runs, so you can copy them.

Requirements
============

* A built image. See :doc:`build-an-image`.
* bhyve on the host.
* For the network: a tap on a NAT'd bridge. Slirp does not answer DHCP
  for this. See :doc:`/recipes/online-installer`.

Boot for BIOS
=============

Load the boot blocks first, then run the VM. ``bhyveload`` must finish
before ``bhyve`` starts. If ``bhyve`` runs first, it fails with "no
bootrom".

.. code-block:: sh

    sudo bhyveload -m 1024M -d dist/FreeBSD-<ver>-<arch>.img vmtest &
    sleep 15

    sudo bhyve -c 2 -m 1024M -H -A -P \
        -s 0:0,hostbridge -s 1:0,lpc \
        -s 2:0,virtio-blk,dist/FreeBSD-<ver>-<arch>.img \
        -l com1,stdio vmtest

``-H`` makes bhyve exit when the guest powers off. Without it, the VM
stays after shutdown. ``-l com1,stdio`` sends the serial console to your
terminal. Run it in ``tmux`` if you want a console you can leave.

Boot for UEFI
=============

The UEFI boot attaches the ESP instead of running ``bhyveload``. The ESP
image is in ``build/<id>/bootblocks/``. See
:doc:`/reference/pipeline`.

Attach the install devices
==========================

The installer looks for a :doc:`/concepts/config-volume` and a target
disk. Attach both, plus a network and audio. The slots map like this:

.. code-block:: sh

    sudo bhyve -c 2 -m 1024M -H -A -P \
        -s 0:0,hostbridge -s 1:0,lpc \
        -s 2:0,virtio-blk,dist/FreeBSD-<ver>-<arch>.img \
        -s 3:0,virtio-blk,/tmp/config-2.img \
        -s 4:0,virtio-blk,/tmp/target.img \
        -s 5:0,virtio-net,tap2 -s 6:0,hda,play=/dev/dsp0 \
        -l com1,stdio vmtest

Slot 2 is the installer image, slot 3 the config volume, slot 4 the
target the install writes to. Build the config volume (a VFAT image
labeled ``config-2``) and an empty target disk before you boot. The test
harness in ``tests/test-install.sh`` shows the exact ``newfs_msdos`` and
``truncate`` calls.

Network
=======

Use a tap on a NAT'd bridge, not slirp. Create the tap and add it to the
bridge first:

.. code-block:: sh

    sudo ifconfig tap2 create
    sudo ifconfig bridge0 addm tap2

The install brings up the network itself. It is a per-install step, not
the installer's job. See :doc:`/recipes/online-installer`.

Audio
=====

The installer beeps at each stage. The ``hda`` device above plays the
beeps through the host sound card. Use ``beepbox -b oss`` in the hook;
the piezo path is silent in a VM. See :doc:`/howto/audio-cues`.

Destroy the VM
==============

When done, destroy the throwaway VM:

.. code-block:: sh

    sudo bhyvectl --destroy --vm=vmtest

Only destroy your own throwaway VMs. Do not destroy other VMs.

Throwaway test
==============

``tests/test-install.sh`` runs the whole install in one shot: it builds a
config volume and a target disk, boots the image, installs, and cleans up.
Use ``-k`` to keep the VM up for inspection.

.. code-block:: sh

    sudo sh tests/test-install.sh
    sudo sh tests/test-install.sh -k

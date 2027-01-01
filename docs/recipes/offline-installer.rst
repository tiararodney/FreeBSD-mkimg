.. _recipe-offline:

#########################
Make an offline installer
#########################

This recipe installs a target with no network. The image carries an
offline package repo, and the install reads it from the disk.

Requirements
============

* A built image that carries the offline package repo. Build it with
  ``OFFLINE_PACKAGES`` set; the build bakes the repo into the image. See
  :doc:`build-an-image` and :doc:`/reference/config`.
* A :doc:`/concepts/config-volume` with ``/install.sh``.
* A target disk for the install to write to.

The image needs no ISO and no network at install time. The packages are
already inside it. Where the build got them (the mounted ISO or a remote
pkg repo) is a build-time choice; see :doc:`/reference/config`.

Config volume
=============

The volume carries the install script and the provisioning data. The
layout is in :doc:`/concepts/config-volume`. For an offline install, the
script must point at the offline repo.

An example script is ``examples/install.sh.offline``. It does three things
that matter:

* It sets ``COMPONENTS`` to ``minimal``. It also adds the extra libraries.
  See :ref:`reference-minimal-libs`.
* It points ``BSDINSTALL_PKG_REPOS_DIR`` at the offline repo in the image.
* It wires the :doc:`/concepts/firstboot` handoff in the post-install.

Do not copy the example blindly. Change it to fit the target.

Partitioning
============

``PARTITIONS`` decides the disk layout; see :ref:`partitions-syntax`. For
an offline install on one disk, name the target disk. Do not use ``DEFAULT`` if the VM has more than one disk.

Run it
======

#. Build the config-2 volume: a small VFAT image labeled ``config-2``,
   holding your ``install.sh``. The full steps are in
   :doc:`/howto/build-a-config-volume`. In short:

   .. code-block:: sh

       dd if=/dev/zero of=/tmp/config-2.img bs=1m count=32
       sudo newfs_msdos -L config-2 /tmp/config-2.img
       sudo mdconfig -a -t vnode -f /tmp/config-2.img -u 9
       sudo mount -t msdosfs /dev/md9 /mnt
       sudo cp install.sh /mnt/install.sh
       sudo umount /mnt
       sudo mdconfig -d -u 9

#. Make an empty target disk for the install to write to.

   .. code-block:: sh

       truncate -s 4G /tmp/target.img

#. Boot the image with the config volume and target disk attached. In
   bhyve they are slots 3 and 4; see :doc:`bhyve-installation`. The
   ``installer`` service finds the config by its ``config-2`` label, runs
   ``/install.sh``, and installs from the offline repo.

#. The install finishes and powers off. Boot the target disk. ``nuageinit``
   provisions it on first boot. See :doc:`/concepts/firstboot`.

Throwaway test
==============

``tests/test-install-offline.sh`` runs the whole install. It needs no
network, uses a VM named ``vmtest``, and destroys it on finish.

To keep the VM up for inspection, use ``-k``. The test beeps at each stage.
See :doc:`/recipes/index` for the audio setup.

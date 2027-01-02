.. _howto-config-volume:

######################
Build a config volume
######################

This page builds the :doc:`/concepts/config-volume`: the separate disk
that carries the install choices. It holds ``/install.sh`` and any
provisioning data. The installer finds it by the label ``config-2``.

One small filesystem forms the volume. Either VFAT or ISO9660 works. VFAT
is easiest to edit, so this page uses VFAT.

Requirements
============

* A FreeBSD host with ``dd``, ``newfs_msdos``, and ``mdconfig``.
* Your ``install.sh``. See :doc:`/concepts/install-content`.

Procedure
=========

#. Make an empty image to hold the volume. 32 MB is plenty.

   .. code-block:: sh

       dd if=/dev/zero of=/tmp/config-2.img bs=1m count=32

#. Format it as VFAT and set the ``config-2`` label. The label is how the
   installer finds it, so it must be ``config-2``.

   .. code-block:: sh

       sudo newfs_msdos -L config-2 /tmp/config-2.img

#. Attach the image, copy the install content onto it, and detach. The
   content is three files: ``install.sh``, ``openstack/latest/user-data``,
   and ``openstack/latest/meta_data.json``. ``nuageinit`` needs the last
   two.

   .. code-block:: sh

       sudo mdconfig -a -t vnode -f /tmp/config-2.img -u 9
       sudo mount -t msdosfs /dev/md9 /mnt
       sudo cp install.sh /mnt/install.sh
       sudo mkdir -p /mnt/openstack/latest
       sudo cp user-data /mnt/openstack/latest/user-data
       sudo cp meta_data.json /mnt/openstack/latest/meta_data.json
       sudo umount /mnt
       sudo mdconfig -d -u 9

The volume now carries the install content. ``user-data`` is a
``#cloud-config`` file; ``meta_data.json`` is the instance metadata. See
:doc:`/concepts/firstboot`.

Use it
======

Attach ``/tmp/config-2.img`` as a disk to the VM (slot 3 in
:doc:`/recipes/bhyve-installation`). On bare metal, put it on a second
USB medium labeled ``config-2``. See
:doc:`/recipes/baremetal-installation`.

The ``installer`` service finds the volume by its label and runs
``/install.sh``. See :doc:`/concepts/install-content`.

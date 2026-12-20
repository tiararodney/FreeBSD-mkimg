.. _recipe-baremetal:

#######################
Install onto bare metal
#######################

This recipe installs onto a real machine. It uses one USB storage medium.
This page covers the USB path; other install paths work the same way.

Requirements
============

* A built image. See :doc:`build-an-image`.
* A USB medium to hold the image.
* A :doc:`/concepts/config-volume` for the target. See below.

Write the image
===============

Write ``dist/<id>.img`` to the USB medium. Use ``dd``. Check the device name
before you write.

.. code-block:: sh

    sudo dd if=dist/FreeBSD-<ver>-<arch>.img of=/dev/daX bs=1m

The image boots on UEFI and BIOS. The machine finds the boot blocks on the
medium.

Config volume
=============

The installer looks for a :doc:`/concepts/config-volume`. On bare metal you
have two choices.

Use two media
-------------

Put the image on one USB medium. Put the config on a second USB medium.
Label the config ``config-2``. Boot the machine. The installer finds the
config by label.

Use one medium
--------------

You can also build one medium that carries both. The medium holds the
installer image and a small config filesystem. The config filesystem has
the label ``config-2``.

To build it, add a config partition to the image before you write it to
USB. The ``mkimg`` step that makes ``dist/<id>.img`` can add one more
partition. See :doc:`/reference/pipeline`. Write the config there and label
it ``config-2``.

.. todo::

    Give the exact ``mkimg`` invocation that adds a config partition to the
    boot medium. This needs one more build flag.

Run it
======

#. Boot the machine from the USB medium. The ``installer`` service runs
   ``/install.sh`` from the config volume.

#. The install partitions the target disk and installs the system.

#. Boot the target. ``nuageinit`` provisions it. See
   :doc:`/concepts/firstboot`.

Audio
=====

On real hardware, the piezo path works. The ``beepbox`` tool uses
``/dev/speaker`` and ``speaker.ko``. The sound-card path also works if the
machine has audio. See ``rootfs-overlay/etc/rc.d/installer.in``.

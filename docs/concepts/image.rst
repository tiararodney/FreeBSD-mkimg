.. _concepts-image:

#####
Image
#####

``make diskimage`` produces one artifact: ``dist/<id>.img`` (where ``<id>``
is ``FreeBSD-<ver>-<arch>``), a bootable
FreeBSD disk image. It boots on UEFI and BIOS. This image is a complete
installer: it partitions a disk, installs a system, and hands the target
to firstboot provisioning. All of it unattended.

The factory builds the whole installer engine into the image. It needs no
external install server, no PXE, no console. Drop in a config volume and
it does the rest.

Image contents
==============

A trimmed FreeBSD world forms the image. One build step strips what an
installer does not need, which keeps it small and fast to boot. See
:doc:`/reference/pipeline`.

Three partitions sit on a GPT disk:

* ``freebsd-boot``. BIOS boot blocks.
* ``efi``. The UEFI system partition.
* ``freebsd-ufs``. The root filesystem.

The root is real UFS, labeled ``rootfs``. The kernel mounts it from
``/dev/gpt/rootfs``.

Boot behavior
=============

At boot the image runs its install engine: an ``rc.d`` service named
``installer``. It

#. finds the :doc:`config-volume`,
#. runs the ``/install.sh`` there, and
#. provisions the target on first boot.

That is the whole engine. Attach a config volume and the image installs.
Attach none and it boots to a login prompt, ready for manual use. The same
image serves every target.

Source of the entry point
=========================

The ``installer`` service is the factory's own addition. A build step adds
it from ``rootfs-overlay/``, alongside the audio cues and boot setup. See
:doc:`/reference/pipeline`.

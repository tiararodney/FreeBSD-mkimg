.. _concepts-image:

#####
Image
#####

``make diskimage`` produces one artifact: ``dist/<id>.img`` (where ``<id>``
is ``FreeBSD-<ver>-<arch>``), a bootable
FreeBSD disk image. It boots on UEFI and BIOS. The image carries an
installer engine: a boot that reaches an unattended install without a
console. The install itself is not baked into the image. It comes from a
config volume. The engine runs whatever install script that volume
provides, then hands the target to firstboot provisioning. What the
install does — which disks to partition, what to provision — is the
install content's choice, not the image's.

A typical install partitions a disk, installs a system, and hands the
target to firstboot provisioning. All of it unattended. That behavior
lives in the install script and the provisioning content on the config
volume. See :doc:`/concepts/config-volume` and
:doc:`/concepts/install-content`.

The factory builds the whole installer engine into the image. It needs no
external install server, no PXE, no console. Drop in a config volume and
the engine runs the install it finds there.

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

That is the whole engine. Attach a config volume and the engine runs the
``/install.sh`` on it. The image does not decide what to install — that
script does. Attach none and the image boots to a login prompt, ready for
manual use. The same image serves every target.

Source of the entry point
=========================

The ``installer`` service is the factory's own addition. A build step adds
it from ``rootfs-overlay/``, alongside the audio cues and boot setup. See
:doc:`/reference/pipeline`.

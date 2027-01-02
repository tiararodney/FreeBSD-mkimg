.. _recipe-build:

##############
Build an image
##############

This recipe turns a FreeBSD ISO URL into a bootable installer image. It
walks you end to end: check the host, run two commands, confirm the
result. The image is ``dist/<id>.img``, ready to boot on UEFI and BIOS.

Requirements
============

* A FreeBSD host. The build needs ``pkg``, ``makefs``, ``mkimg``,
  ``mdconfig``, ``gpart``, and ``fetch``. ``./configure`` checks for them
  and names any that are missing.
* The disc1 ISO URL. The build fetches it on the first run and caches it.

Procedure
=========

The build is keyed off a FreeBSD disc1 image. ``configure`` reads its URL
to learn the version and arch. The image is a source: the world and any
offline packages come from it, or from the remote pkg repo instead.

#. Pick the ISO URL. Both ``.iso`` and ``.iso.xz`` work; the build
   auto-detects ``.xz`` and decompresses it. A disc1 image looks like:

   .. code-block:: text

       https://download.freebsd.org/releases/ISO-IMAGES/15.2/FreeBSD-15.2-RELEASE-amd64-disc1.iso

#. Configure the build. The ISO URL is optional: with no URL, configure
   defaults to a recent disc1 image and prints the URL it uses. Pass
   ``--with-iso-from-url=URL`` to pick your own. ``configure`` derives the
   version, arch, and package repo from the URL.

   .. code-block:: sh

       ./configure --with-iso-from-url=URL

   Or accept the default:

   .. code-block:: sh

       ./configure

   This writes ``Makefile`` and ``.env``. It also fetches the ISO on the
   first run and attaches it. Knobs live in ``.env``; see
   :doc:`/reference/config`.

#. Build the image. Run as root.

   .. code-block:: sh

       sudo make diskimage

   This runs the whole pipeline: install the world, prune it, stage any
   offline repo, trim the kernel, add the installer engine and bootloader,
   then pack the disk image. The steps are in
   :doc:`/reference/pipeline`.

   To get a bootable ISO instead of a disk image, build the ISO target:

   .. code-block:: sh

       sudo make isodisk

   The output is ``dist/<id>.iso``. It is a hybrid ISO: one file that boots
   on both UEFI and BIOS, meant to attach as installation media (for
   example, the virtual DVD of a new VM). It carries the same world as the
   ``.img``; only the boot medium differs. You can build both; each is
   independent of the other.

Check the result
================

The output is ``dist/<id>.img``, where ``<id>`` is
``FreeBSD-<ver>-<arch>`` (for example ``FreeBSD-15.2-amd64.img``). Confirm
it exists and check its size:

.. code-block:: sh

    ls -lh dist/

A 15.2 amd64 build is about 373 MB with an offline repo, or about 283 MB
without one. ``gpart show dist/<id>.img`` lists the GPT: a BIOS boot
block, an EFI partition, and the root filesystem labeled ``rootfs``. If
you ran ``make isodisk``, ``dist/<id>.iso`` is the install-media ISO.

Next steps
==========

The image is a generic installer vehicle. To run it, use
:doc:`bhyve-installation`. To install a target, use
:doc:`offline-installer` or :doc:`online-installer`. What the install
does comes from a :doc:`/concepts/config-volume`.

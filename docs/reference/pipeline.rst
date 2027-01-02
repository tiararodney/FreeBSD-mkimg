.. _reference-pipeline:

##############
Build pipeline
##############

The build is a chain of steps that ``make diskimage`` runs in order. Each
step is one script in ``scripts/``. Order is fixed: later steps consume the
output of earlier ones.

.. _pipeline-order:

Build steps
===========

======== =============== ===============================================
Order    Make target     What it does
======== =============== ===============================================
1        ``base``        Install the world into ``build/<id>/rootfs/base``.
2        ``prune``       Drop what an installer does not need.
3        ``offline-``    Stage the offline package repo.
         ``packages``
4        ``trim-kernel`` Keep only the listed kernel modules.
5        ``installer``   Add the ``installer`` entry point.
6        ``bootloader``  Stage the shared boot blocks.
7        ``diskimage``   Make the GPT disk image.
7        ``isodisk``     Make the bootable hybrid ISO.
======== =============== ===============================================

Steps 1 to 6 build one shared, target-agnostic world in
``build/<id>/rootfs/base``. Step 7 splits into two output targets. Each
stages its own copy of the base world (``rootfs/disk`` or ``rootfs/iso``),
writes the root config that its boot medium needs, and bakes that. The base
tree is never changed, so ``diskimage`` and ``isodisk`` are independent: run
one, the other, or both, in any order.

What prune removes
==================

``prune`` shrinks the image. It removes:

* static libraries (``*.a``)
* the ``rescue`` set
* most of ``/usr/share/misc`` (it keeps ``termcap`` and ``magic``)
* internationalization data
* the ``boot/firmware`` directory
* old package archives

The ``trim-kernel`` step keeps only the modules in
``INSTALLER_KERNEL_MODULES``. See :doc:`config`.

Offline repo
============

The ``offline-packages`` step builds a package repo inside the image. The
install script reads it when there is no network. See
:doc:`/concepts/install-content`.

The step resolves the dependency set for ``OFFLINE_PACKAGES``. It stages
those ``.pkg`` files. Then it runs ``pkg repo`` to build the index.

Prune before offline-packages
=============================

``prune`` wipes ``usr/freebsd-packages/``, and ``offline-packages``
rebuilds it fresh. This is intentional: it avoids a double strip. The order
in :ref:`pipeline-order` matters.

Output
======

The last step writes either ``dist/<id>.img`` (from ``diskimage``) or
``dist/<id>.iso`` (from ``isodisk``), where ``<id>`` is
``FreeBSD-<ver>-<arch>``. The ``bootblocks/``, ``root.fs``, and the
``rootfs/disk`` / ``rootfs/iso`` staged trees are intermediates under
``build/<id>/``. See :doc:`/concepts/image` for what is in the image.

The ``.img`` is a bootable GPT disk. The ``.iso`` is a bootable hybrid ISO:
one file that boots on both UEFI and BIOS, meant to attach as installation
media. It carries the same world; only the boot medium differs.

ISO boot needs Rock Ridge
=========================

``isodisk`` builds the ISO with Rock Ridge (``makefs -o rockridge``). Without
it the ISO 9660 name mapping breaks the boot loader's lookup of
``/boot/lua/loader.lua``, and the image does not boot. This is a property of
ISO 9660, not of the toolchain.

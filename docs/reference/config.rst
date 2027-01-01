.. _reference-config:

#############
Configuration
#############

Build configuration has two stages: ``./configure``, then ``.env``.

Configure input
===============

``configure`` takes the ISO URL as its input. The URL is optional: with
none, configure defaults to a recent disc1 image and prints the URL it
uses. Both ``.iso`` and ``.iso.xz`` work.

.. code-block:: sh

    ./configure --with-iso-from-url=URL   # pick your own ISO
    ./configure                           # accept the default disc1

Configure derives the rest from the URL name: the version, the
architecture, the package repo URL, and the checksum URL. If the URL ends
in ``.xz``, configure decompresses the ISO after fetch.

Required tools
--------------

Configure verifies these programs exist before it continues:

``pkg``, ``makefs``, ``mkimg``, ``mdconfig``, ``newfs_msdos``, ``fetch``,
``xz``, ``sha256sum``, ``gpart``, ``fsck``.

Base POSIX tools (``sh``, ``sed``, ``awk``, ``grep``, ``dd``, ``tar``,
``mount``) are assumed present on a FreeBSD host.

Build environment
=================

Configure writes ``.env``, which the Makefile reads. Values are Make-only:
they need no quotes, and spaces are fine.

Before it writes anything, configure checks for the build tools. It reports
every missing tool at once and stops. Install them and re-run configure.

The build and output directories are namespaced by version and arch:

.. code-block:: text

    build/FreeBSD-<ver>-<arch>/      # the world + intermediates
    dist/FreeBSD-<ver>-<arch>.img    # the disk image (the only output)
    .cache/FreeBSD-<ver>-<arch>/     # fetched packages and ISO

``build/FreeBSD-<ver>-<arch>/`` holds the world under ``rootfs/``, plus
the ``bootblocks/`` and ``root.fs`` intermediates. ``dist/`` holds only the
finished image. The version and arch use hyphens, so the names are clean
filesystem paths. One checkout can build several targets side by side; the
trees do not collide.

The key settings are:

``PKG_SOURCE``
    Where ``make base`` gets the world. Use ``remote`` or ``iso``.

``PACKAGES``
    The pkgbase components to install into the image.

``OFFLINE_PACKAGES``
    The packages to stage into the offline repo. Do not quote this value.

``INSTALLER_PACKAGES``
    The packages to add to the installer image.

``INSTALLER_KERNEL_MODULES``
    The kernel modules to keep. The trim step uses this list.

``PKG_CACHE_DIR``
    Where the package cache lives. It is inside the project.

Package source
==============

``PKG_SOURCE`` decides where the build reads packages from:

================= ================================== =============
``PKG_SOURCE``    Source                             Needs disc1
================= ================================== =============
``remote``        fetch from the pkgbase repo        no
``iso``           the disc1 offline repo             yes
================= ================================== =============

Kernel note
-----------

The ``remote`` ``FreeBSD-kernel-generic`` package holds a monolithic
kernel. It has no loadable ``.ko`` modules, so ``trim-kernel`` has nothing
to trim. The ``iso`` disc1 kernel ships many modules and trims to the
keep-list.

.. _reference-minimal-libs:

Extra libraries for minimal
===========================

The ``minimal`` pkgbase component leaves out some runtime libraries that
the target needs. Add them to ``OFFLINE_PACKAGES``, then install them in
the post-install chroot with ``pkg install``.

Do not install the whole ``base`` component. That is much larger.

.. list-table::
    :header-rows: 1
    :widths: 30 35 35

    * - Package
      - Provides
      - Needed by
    * - ``FreeBSD-libcasper``
      - ``libcasper.so.1``, ``libcap_net.so.1``
      - ``logger``, ``syslogd``, ``sha256``
    * - ``FreeBSD-libarchive``
      - ``libarchive.so.7``
      - ``pkg``
    * - ``FreeBSD-openssl-lib``
      - ``libssl.so.35``
      - ``pkg``
    * - ``FreeBSD-libucl``
      - ``libprivateucl.so.1``
      - ``nuageinit``
    * - ``FreeBSD-libyaml``
      - ``libprivateyaml.so.1``
      - ``nuageinit``

The full install flow is in :doc:`/concepts/install-content`.

.. _partitions-syntax:

PARTITIONS
==========

``PARTITIONS`` describes the disk layout. The install sets it in the
preamble; see :doc:`/concepts/install-content`.

The syntax is not ours. ``scriptedpart`` (part of ``bsdinstall``) parses
it. Read the form of the value in the FreeBSD
`bsdinstall(8) <https://docs.freebsd.org/en/books/handbook/bsdinstall/>`_
and `diskpart(8) <https://www.freebsd.org/cgi/man.cgi?query=diskpart>`_
manuals. We do not restate it here. One line of that grammar is common:

.. code-block:: text

    PARTITIONS='vtbd2 gpt { auto freebsd-ufs / }'

``auto`` means "take the rest of the disk".

Our engine adds two rules on top of the syntax:

* Do not list an ``efi`` partition. The install creates the boot and EFI
  partitions on the disk that holds ``/``. Listing one by hand breaks the
  install.
* If the VM has more than one disk, name the target disk. Do not use
  ``DEFAULT``. ``DEFAULT`` opens a disk-selection prompt and the
  unattended install stops.

.. _rootfs-fstab-label:

Root device and fstab
=====================

``scriptedpart`` writes a fixed device path into the target ``fstab``, such
as ``/dev/vtbd2p2``. When the target boots, the hypervisor may name the
disk a different ``vtbdN``. Then ``mountroot`` cannot find the root and the
boot stops.

Make the root device independent of the disk name. Set a GPT label and
point ``fstab`` at it. Do this in the post-install chroot:

.. code-block:: sh

    gpart modify -i <idx> -l rootfs <disk>
    # then write /dev/gpt/rootfs  /  ufs  rw  1  1  into the target fstab

Use ``gpart modify``, not ``gpart label``. There is no ``gpart label``
command. Also add ``geom_label_load="YES"`` to the target
``/boot/loader.conf``, so ``/dev/gpt/rootfs`` resolves at boot. Verify the
label landed with ``gpart show -l``.

.. todo:: Show the full post-install snippet from the example install scripts.

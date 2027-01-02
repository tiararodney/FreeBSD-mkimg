.. _reference-scripts:

#######
Scripts
#######

Each script is one build step. The Makefile calls them, or you can run
them by hand. Scripts assume root but never invoke ``sudo``; you choose how
to run as root.

Naming follows order: the number is the step.

.. list-table::
    :header-rows: 1
    :widths: 10 25 65

    * - File
      - Step
      - Purpose
    * - ``00-base.sh``
      - base
      - Install the packages into ``build/``. It takes a source flag.
    * - ``01-prune.sh``
      - prune
      - Drop the unneeded files. See :doc:`pipeline`.
    * - ``02-trim-kernel.sh``
      - trim-kernel
      - Keep only the listed modules. It takes the list with ``-k``.
    * - ``03-offline-packages.sh``
      - offline-packages
      - Stage the offline package repo.
    * - ``04-installer.sh``
      - installer
      - Overlay ``rootfs-overlay/`` and enable the entry point.
    * - ``05-beepbox.sh``
      - (helper)
      - Build the ``beepbox`` audio tool into the image.
    * - ``06-bootloader.sh``
      - bootloader
      - Stage the shared boot blocks (BIOS + UEFI).
    * - ``07-diskimage.sh``
      - diskimage
      - Make the GPT disk image.
    * - ``08-isodisk.sh``
      - isodisk
      - Make the bootable hybrid ISO.

Shared flags
============

The scripts share some flags:

``-b``
    The build directory. Usually ``./build``.
``-d``
    The output directory. Usually ``./dist``.

Check a script's ``usage()`` for its own flags. Do not guess.

Test scripts
============

The ``test-*.sh`` scripts are throwaway tests. Each uses a VM named
``vmtest`` and destroys it on finish. They never touch other VMs.

See :doc:`/recipes/index` for the test procedures.

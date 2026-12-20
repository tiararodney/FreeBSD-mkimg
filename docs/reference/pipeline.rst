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
1        ``base``        Install the world into ``build/<id>/rootfs``.
2        ``prune``       Drop what an installer does not need.
3        ``offline-``    Stage the offline package repo.
         ``packages``
4        ``trim-kernel`` Keep only the listed kernel modules.
5        ``installer``   Add the ``installer`` entry point.
6        ``bootloader``  Stage the boot blocks and the fstab.
7        ``diskimage``   Make the GPT disk image.
======== =============== ===============================================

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

The last step writes ``dist/<id>.img``, where ``<id>`` is
``FreeBSD-<ver>-<arch>``. The ``bootblocks/`` and ``root.fs`` intermediates
are staged under ``build/<id>/``. See :doc:`/concepts/image` for what is in
the image.

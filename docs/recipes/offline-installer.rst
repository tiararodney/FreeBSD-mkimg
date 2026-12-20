.. _recipe-offline:

#########################
Make an offline installer
#########################

This recipe installs a target with no network. The image carries an
offline package repo, and the install reads it from the disk.

Requirements
============

* A built image. See :doc:`build-an-image`.
* The ``iso`` package source, so the offline repo is in the image. See
  :doc:`/reference/config`.
* A :doc:`/concepts/config-volume` with ``/install.sh``.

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

#. Build a config volume with the install script. The test script shows
   how. See ``scripts/test-install-offline.sh``.

#. Attach the config volume and a target disk to the VM.

#. Boot the image. The ``installer`` service runs ``/install.sh``. It
   partitions the disk, installs from the offline repo, and wires the
   firstboot handoff.

#. The install finishes and shuts down. Boot the target. ``nuageinit``
   provisions it. See :doc:`/concepts/firstboot`.

Throwaway test
==============

``scripts/test-install-offline.sh`` runs the whole install. It needs no
network, uses a VM named ``vmtest``, and destroys it on finish.

To keep the VM up for inspection, use ``-k``. The test beeps at each stage.
See :doc:`/recipes/index` for the audio setup.

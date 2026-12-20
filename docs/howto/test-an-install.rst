.. _howto-test:

###############
Test an install
###############

The project ships throwaway tests that run a real install in a VM. Each
uses a VM named ``vmtest``, destroys it on finish, and never touches other
VMs.

Requirements
============

* A built image. See :doc:`/recipes/build-an-image`.
* Root on the host. The tests use ``bhyve``.

Test scripts
============

There are two install tests. They differ in where the packages come from.

``scripts/test-install-offline.sh``
    Runs an offline install. It needs no network. See
    :doc:`/recipes/offline-installer`.

``scripts/test-install.sh``
    Runs an online install. It needs a network. See
    :doc:`/recipes/online-installer`.

There is also ``scripts/test-boot-target.sh``. It runs the offline install
and then boots the installed target. Use it to check the
:doc:`/concepts/firstboot` handoff.

Run a test
==========

Run the test as root. It prints the progress and the result.

.. code-block:: sh

    sudo sh scripts/test-install-offline.sh

To keep the VM up for inspection, use ``-k``.

.. code-block:: sh

    sudo sh scripts/test-install-offline.sh -k

What a test does
================

Each test builds a :doc:`/concepts/config-volume`, attaches it and a
target disk to the VM, then boots the image. It watches the install and
reports. The offline test also checks that the target provisioned.

Read the output. The test says where the serial log is. Check the log if
the install stops.

Safety
======

The tests destroy the ``vmtest`` VM when they end. They do not touch other
VMs. Do not point the tests at another VM. If a test stops early, clean up
the VM by hand.

.. code-block:: sh

    sudo bhyvectl --destroy --vm=vmtest

Only do this for your own throwaway VMs.

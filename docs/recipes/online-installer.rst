.. _recipe-online:

########################
Make an online installer
########################

This recipe installs a target from a package repo. The install fetches the
packages over the network.

Requirements
============

* A built image. See :doc:`build-an-image`.
* A :doc:`/concepts/config-volume` with ``/install.sh``.
* A network for the VM. This is a per-install choice. See below.

Online versus offline
=====================

An online install reads packages from a repo. It does not need the offline
repo in the image. An offline install reads from the image. See
:doc:`offline-installer`.

Config volume
=============

The install script is ``examples/install.sh.sample``. It sets
``COMPONENTS`` and points the install at a package repo.

For the minimal target, add the extra libraries. See
:ref:`reference-minimal-libs`. This step is the same as offline. The
difference is where the packages come from.

Network
=======

The ``installer`` hook does not bring up the network. It runs before
networking. Whether the install needs the network is a per-install choice.

For an online install, bring up the network in the script preamble. The
preamble is the part before the first ``#!/`` line. ``bsdinstall`` sources
it before the install steps run. Set a static address or run ``dhclient``.

The test setup uses a tap and a bridge. bhyve slirp does not answer DHCP
for this. The details are in ``tests/test-install.sh``.

Network gotchas
---------------

These cost time to find. They apply to the test harness.

* **Settle first.** The hook runs before networking. ``ifconfig`` and
  ``dhclient`` can hang until the stack settles. Sleep first. The example
  preambles use ``sleep 15``.
* **Use a reachable DNS.** The host here runs ``dnsmasq`` on loopback only,
  so the bridge address does not answer DNS. Point the guest at a resolver
  the NAT forwards, such as ``1.1.1.1``.
* **Static address on the bridge subnet.** Give the guest a static address
  on the bridge network and the host as gateway. See
  ``tests/test-install.sh``.

Run it
======

#. Build the config-2 volume with your ``install.sh``. The steps are in
   :doc:`/howto/build-a-config-volume`. The difference from offline is
   what the script sets: point it at a package repo, and bring up the
   network in the preamble.

#. Make an empty target disk and bring up the tap on the bridge.

   .. code-block:: sh

       truncate -s 4G /tmp/target.img
       sudo ifconfig tap2 create
       sudo ifconfig bridge0 addm tap2

#. Boot the image with the config volume, target disk, and network
   attached. In bhyve: slots 3 (config), 4 (target), 5 (tap); see
   :doc:`bhyve-installation`. The install brings up the network in the
   preamble, fetches the packages, and installs the target.

#. Boot the target disk. ``nuageinit`` provisions it. See
   :doc:`/concepts/firstboot`.

Throwaway test
==============

``tests/test-install.sh`` runs the online install. It uses a VM named
``vmtest`` and destroys it on finish.

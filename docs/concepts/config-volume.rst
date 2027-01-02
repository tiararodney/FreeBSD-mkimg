.. _concepts-config-volume:

#############
Config volume
#############

A separate disk carries the install choices: the config volume. Attach it
at deploy time. Keeping the choices out of the image is what makes one
image serve every target.

One small filesystem forms the volume, labeled ``config-2``. Use ISO9660
or VFAT. Both the image and the target find it by that label.

Volume layout
=============

Two parts live on the volume:

.. code-block:: text

    /install.sh                 # the install script
    /openstack/latest/          # the firstboot provisioning data

``/install.sh``
---------------

This install script says what to install and how to partition the disk.
The ``installer`` service runs it at boot. See :doc:`install-content`.

``/openstack/latest/``
----------------------

Firstboot provisioning data lives here. ``nuageinit`` reads it after the
target is installed, then sets the hostname, SSH keys, and network. Two
files:

.. code-block:: text

    /openstack/latest/user-data       # the #cloud-config (users, hostname)
    /openstack/latest/meta_data.json  # the instance metadata

``nuageinit`` needs both. See :doc:`firstboot`.

Why a separate volume
=====================

One image serves many targets. Each target gets its own choices from its
own config volume. Change the volume to change the target; the image stays
the same. This is the design that lets a single build deploy fleet-wide.

Label contract
==============

Lookup happens by label. The image searches for a device labeled
``config-2``. ``nuageinit`` uses the same convention, so one volume serves
both the installer and the target.

Either ISO9660 or VFAT works. VFAT is easiest to edit. To build one, see
:doc:`/howto/build-a-config-volume`.

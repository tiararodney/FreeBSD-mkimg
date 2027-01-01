.. _concepts-firstboot:

#################
Firstboot handoff
#################

Once the install lays down the target, the target provisions itself. That
provisioning step is *firstboot*. It runs once, on the first boot of the
installed system. The install script sets up this handoff.

``nuageinit`` does the work. It arrives in the target as pkgbase content
chosen by the install script, so the target provisions itself with no
external server. See :doc:`install-content`.

Handoff sequence
================

The install writes two things into the target:

* ``/firstboot``. An empty sentinel file. ``/etc/rc`` runs the firstboot
  scripts while it is present, then removes it.
* ``nuageinit_enable="YES"`` in ``/etc/rc.conf``. This turns ``nuageinit``
  on.

On the target's first boot, ``/etc/rc`` runs ``nuageinit``. It reads the
:doc:`config-volume`, applies the ``openstack/latest/`` data, and sets the
hostname, SSH keys, and network. It then removes ``/firstboot``. Later
boots skip the step.

What nuageinit reads
====================

``nuageinit`` reads ``/openstack/latest/`` on the config volume. Two files
matter:

``meta_data.json``
    Sets the hostname and instance identity.

``user_data``
    A script to run. Use it for any custom setup.

The post-install of ``examples/install.sh.offline`` wires this handoff: it
creates the ``/firstboot`` sentinel and sets ``nuageinit_enable="YES"``.
Copy that block into your install script. See :doc:`install-content` for
where the post-install runs.

Why nuageinit stays out of the image
====================================

``nuageinit`` belongs to the *target*, not the installer. The installer
installs; the target provisions. Separating the two keeps the image generic
and reusable. The image does carry ``nuageinit`` too, since it builds from
the same ``minimal`` set; that costs nothing.

Order of operations
===================

The sequence is fixed:

#. Boot the image. It installs the target from ``/install.sh``.
#. The install writes ``/firstboot`` and enables ``nuageinit``.
#. The target reboots (or you boot it).
#. ``nuageinit`` runs once and provisions the target.

Steps 1 and 2 are the :doc:`install-content`. Steps 3 and 4 are this page.

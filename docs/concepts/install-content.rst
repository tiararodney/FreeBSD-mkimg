.. _concepts-install-content:

###############
Install content
###############

Install content says *what* to install. It lives in ``/install.sh`` on the
:doc:`config-volume`, not in the image.

The ``installer`` service runs this script through ``bsdinstall``. The
script is unattended: it asks no questions.

Script layout
=============

The script splits at the first ``#!/`` line.

Preamble
--------

Everything *before* the first ``#!/`` is the preamble. ``bsdinstall``
sources it. Set the install variables here. The key ones are:

``PARTITIONS``
    Disk layout. See :ref:`partitions-syntax`.

``COMPONENTS``
    pkgbase components to install. This decides the target content.

``BSDINSTALL_PKG_REPOS_DIR``
    Where the install reads packages from.

Setup steps can also run here, such as bringing up the network. That is a
per-install choice you control.

Post-install
------------

Everything *after* the first ``#!/`` runs in the target. ``bsdinstall``
runs it in a chroot after the install. Use it to wire the
:doc:`firstboot` handoff.

Knobs
=====

Full knob list: :doc:`/reference/config`. The example scripts show the
knobs in use: ``examples/install.sh.offline`` (offline install) and
``examples/install.sh.sample`` (online). Do not copy them blindly. Change
them to fit the target.

Choosing the target content
===========================

``COMPONENTS`` decides what the target gets. ``minimal`` gives a small,
lean target. ``base`` gives a complete system. Both are one line. The extra
libraries that round out ``minimal`` are listed in
:doc:`/reference/config`.

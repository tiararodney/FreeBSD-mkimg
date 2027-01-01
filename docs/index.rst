##########################################
FreeBSD Installer Image Recipe
##########################################

This project is a complete image factory. One command turns a FreeBSD ISO
URL into a bootable installer image. The image boots unattended and runs
whatever install a config volume supplies. A typical install lays down a
target and hands it to firstboot provisioning. See :doc:`/concepts/image`.

Three commands build everything:

.. code-block:: sh

    ./configure --with-iso-from-url=URL
    sudo make diskimage
    # -> dist/FreeBSD-<ver>-<arch>.img

The result boots on UEFI and BIOS. It installs a target from the config you
attach. It provisions the target on first boot. No console, no prompts.

Project overview lives in the repository ``README.md``. This set explains
how it fits together and gives the procedures.

Reading order
=============

* :doc:`concepts/index` explains how the factory works. Read it first.
  The procedures reference it rather than restate it.
* :doc:`reference/index` lists every knob and every build step.
* :doc:`howto/index` gives focused single-task procedures.
* :doc:`recipes/index` gives the end-to-end procedures.

Contents
==========

.. toctree::
    :maxdepth: 2
    :caption: Contents

    concepts/index
    reference/index
    howto/index
    recipes/index

.. toctree::
    :maxdepth: 1
    :caption: Appendices

    glossary


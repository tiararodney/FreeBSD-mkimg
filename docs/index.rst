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

* :doc:`recipes/index` gives the end-to-end procedures. Start here to get
  something built and running.
* :doc:`howto/index` gives focused single-task procedures.
* :doc:`concepts/index` explains how the factory works. Read it when you
  want the "why" behind the steps.
* :doc:`reference/index` lists every knob and every build step.

Contents
==========

.. toctree::
    :maxdepth: 2
    :caption: Contents

    recipes/index
    howto/index
    concepts/index
    reference/index

.. toctree::
    :maxdepth: 1
    :caption: Appendices

    glossary


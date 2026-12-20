.. _recipe-build:

##############
Build an image
##############

This recipe makes the installer image. Two inputs: a FreeBSD host and the
disc1 ISO URL. The output is ``dist/<id>.img``, ready to boot.

Requirements
============

* A FreeBSD host.
* The disc1 ISO URL. The build can fetch it. See
  :doc:`/reference/config`.

Procedure
=========

#. Configure the build. The ISO URL is the only input.

   .. code-block:: sh

       ./configure --with-iso-from-url=URL

#. Build the image. Run as root.

   .. code-block:: sh

       sudo make diskimage

This runs the whole pipeline. Steps: :doc:`/reference/pipeline`.
Knobs: :doc:`/reference/config`.

Check the result
================

The output is ``dist/<id>.img``, a GPT disk image that boots on UEFI and
BIOS (``<id>`` is ``FreeBSD-<ver>-<arch>``). See :doc:`/concepts/image`
for what is inside.

Next steps
==========

To run the image, use :doc:`bhyve-installation`. To install a target, use
:doc:`offline-installer` or :doc:`online-installer`.

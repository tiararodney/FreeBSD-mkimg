#######
Recipes
#######

These pages give the end-to-end procedures. Each recipe is self-contained
for the happy path: follow the steps and you get a result. The concepts
and reference pages hold the depth behind the steps; open them when you
want the "why".

The recipes are named for the job they do. Pick the one that fits.

.. toctree::
    :maxdepth: 1

    build-an-image
    offline-installer
    online-installer
    bhyve-installation
    hyperv-installation
    baremetal-installation

Which recipe?
=============

=========================================== ==================================
You want to...                              Use
=========================================== ==================================
Build the image                             :doc:`build-an-image`
Install a target with no network            :doc:`offline-installer`
Install a target from a package repo        :doc:`online-installer`
Run the image in bhyve                      :doc:`bhyve-installation`
Install on a Hyper-V host                   :doc:`hyperv-installation`
Install onto a real machine                 :doc:`baremetal-installation`
=========================================== ==================================

Common build step
=================

Every recipe needs a built image, and that build step is the same for all.
See :doc:`build-an-image`. The other recipes start from a built image and
do not repeat the build.

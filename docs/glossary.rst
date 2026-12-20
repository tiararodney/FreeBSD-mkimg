########
Glossary
########

.. glossary::
    :sorted:

    config volume
        The separate disk that carries the install choices. It has the
        label ``config-2``. See :doc:`concepts/config-volume`.

    config-2
        The label of the :term:`config volume`. Both the image and the
        target look for this label.

    image
        The bootable installer disk. It is ``dist/<id>.img``, where ``<id>``
        is ``FreeBSD-<ver>-<arch>``. See
        :doc:`concepts/image`.

    installer
        The ``rc.d`` entry point in the image. It runs ``/install.sh`` from
        the :term:`config volume`. See :doc:`concepts/image`.

    install.sh
        The install script on the :term:`config volume`. It says what to
        install and how to partition. See :doc:`concepts/install-content`.

    firstboot
        The provisioning step that runs once, on the first boot of the
        installed target. See :doc:`concepts/firstboot`.

    nuageinit
        The tool that does the :term:`firstboot` provisioning. It reads
        ``openstack/latest/`` from the :term:`config volume`.

    pkgbase
        The FreeBSD package-based install. It installs a system from
        ``FreeBSD-*`` packages.

    component
        A named set of pkgbase packages. For example ``minimal`` or
        ``base``. ``COMPONENTS`` selects them.

    UFS
        The UNIX Filesystem. The image root is UFS. Its label is
        ``rootfs``.

    GPT
        The GUID Partition Table. The image uses GPT. It holds the BIOS,
        UEFI, and UFS partitions.

    bhyve
        The FreeBSD hypervisor. It is the reference way to run the image.
        The image is portable and runs on other hypervisors too.

    beepbox
        The audio tool in the image. It plays the install cues. See
        :doc:`/recipes/index`.

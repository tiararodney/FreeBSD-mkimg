.. _recipe-hyperv:

##################
Install on Hyper-V
##################

This recipe installs the image on a Hyper-V host. The image is generic;
Hyper-V is one target. The steps below run in PowerShell on the Windows
host. The image does the same job here as on bhyve or real hardware: it
boots, finds the config volume, and runs the unattended install.

Requirements
============

* A built ISO. See :doc:`build-an-image`.
* A Windows host with Hyper-V and the Hyper-V PowerShell module.
* A config volume with the install content. See
  :doc:`/howto/build-a-config-volume`.

Generation 1 or 2
=================

Both generations boot the ISO. Generation 2 (UEFI) is the modern default;
Generation 1 (BIOS) also works. For Generation 2, turn Secure Boot off and
set the DVD as the first boot device (below). The image boots both BIOS and
UEFI, so either generation works.

Build the ISO
=============

On the FreeBSD build host:

.. code-block:: sh

    sudo make isodisk

This writes ``dist/FreeBSD-<ver>-<arch>.iso``. Copy it to the Windows host.

Create the VM
=============

.. code-block:: powershell

    New-VM -Name vmtest -MemoryStartupBytes 2GB -Generation 2 `
        -SwitchName "Default Switch" -NoVHD
    Set-VM -Name vmtest -ProcessorCount 2 -AutomaticCheckpointsEnabled $false
    Add-VMDvdDrive -VMName vmtest -Path C:\FreeBSD-<ver>-<arch>.iso
    $dvd = Get-VMDvdDrive -VMName vmtest
    Set-VMFirmware -VMName vmtest -EnableSecureBoot Off -FirstBootDevice $dvd

Create the disks
================

The config volume and the target disk are VHDX files. Use ``New-VHD``.
Over SSH it prints a spurious "Access is denied" error but creates the
file. Do not use ``diskpart`` to make the VHDX; those break boot.

.. code-block:: powershell

    New-VHD -Path C:\config-2.vhdx -SizeBytes 64MB -Fixed
    New-VHD -Path C:\target.vhdx -SizeBytes 16GB -Fixed

Mount the config VHDX, format it FAT32 with the label ``config-2``, and
copy the install content onto it. The content is three files:
``install.sh``, ``openstack/latest/user-data``, and
``openstack/latest/meta_data.json``. nuageinit needs the last two.

.. code-block:: powershell

    Mount-VHD -Path C:\config-2.vhdx
    $d = (Get-VHD C:\config-2.vhdx | Get-Disk | Get-Partition |
        Where-Object DriveLetter).DriveLetter
    Format-Volume -DriveLetter $d -FileSystem FAT32 -NewFileSystemLabel config-2
    # copy install.sh, openstack/latest/user-data, openstack/latest/meta_data.json
    Dismount-VHD C:\config-2.vhdx

Attach and boot
===============

.. code-block:: powershell

    Add-VMHardDiskDrive -VMName vmtest -Path C:\config-2.vhdx
    Add-VMHardDiskDrive -VMName vmtest -Path C:\target.vhdx
    Start-VM -Name vmtest

The install runs unattended and the guest powers itself off when done.
Watch it with the serial console; see :doc:`/howto/hyperv-serial-console`.

Boot the target
===============

After the install, remove the DVD and boot from the target disk. For
Generation 2, set the target disk as the first boot device:

.. code-block:: powershell

    Remove-VMDvdDrive -VMName vmtest
    $hdd = Get-VMHardDiskDrive -VMName vmtest | Select-Object -First 1
    Set-VMFirmware -VMName vmtest -FirstBootDevice $hdd
    Start-VM -Name vmtest

The target runs nuageinit on first boot and provisions from the config
volume. Watch it with the serial console; see
:doc:`/howto/hyperv-serial-console`.

Audio
=====

Hyper-V exposes no audio device to the guest. The installer's beeps are a
no-op there; the install proceeds silently. See :doc:`/howto/audio-cues`.

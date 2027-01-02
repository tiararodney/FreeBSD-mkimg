.. _howto-hyperv-serial:

###########################
Read a Hyper-V serial pipe
###########################

A Hyper-V guest writes its console to a named pipe. Reading that pipe is
how you see what a headless guest prints. This page holds the details that
are easy to get wrong. Getting them wrong gives a silent pipe, which looks
like a guest that does not boot when it does.

Assign the pipe first
=====================

Set the COM port on the guest before you power it on. Generation 2 guests
do not show COM ports in the Hyper-V Manager window, so set it in
PowerShell:

.. code-block:: powershell

    Set-VMComPort -VMName <vm> -Number 1 -Path '\\.\pipe\<name>'

Power-cycle the guest after you change the serial setting. A change made
to a running guest does not take effect.

Open the pipe duplex
====================

Hyper-V creates the pipe with read and write access. A client that opens
it read-only fails to connect. Open it ``InOut``:

.. code-block:: powershell

    $p = New-Object System.IO.Pipes.NamedPipeClientStream(
        '.', '<name>', [System.IO.Pipes.PipeDirection]::InOut)
    $p.Connect(20000)

Read raw bytes, not lines
=========================

``StreamReader.Peek()`` does not reliably report incoming bytes on a
named pipe, and ``ReadLine()`` blocks until a newline arrives. A console
stream has no newlines at the start, so it hangs. Read raw bytes:

.. code-block:: powershell

    $buf = New-Object byte[] 8192
    $n = $p.Read($buf, 0, $buf.Length)     # blocks until bytes arrive
    [Text.Encoding]::ASCII.GetString($buf, 0, $n)

Connect after the guest starts
==============================

The guest's worker process (``vmwp.exe``) creates the pipe when the guest
powers on. A client that connects before the pipe exists gets a semaphore
timeout. Start the guest, then connect.

Do not silence errors
=====================

A script that sets ``$ErrorActionPreference = "SilentlyContinue"`` hides
the connect and read errors that explain a silent pipe. Leave it at
``Continue`` while you debug.

Match the guest
===============

The guest must write to serial. In ``/boot/loader.conf`` set the console
for both the loader and the kernel:

.. code-block:: text

    comconsole_speed="115200"
    boot_multicons="YES"
    boot_serial="YES"
    console="comconsole,vidconsole"
    hint.uart.0.flags="0x10"

The last line marks COM1 (uart0 at ``0x3f8``) as a kernel console. Without
it the kernel drops serial output after the loader, and the pipe goes
silent part-way through boot.

Match the framing on the client: 115200, 8 data bits, no parity, one stop
bit. A terminal client such as PuTTY works:

.. code-block:: text

    putty.exe -serial \\.\pipe\<name> -sercfg 115200,8,N,1,N

A silent pipe is not proof
==========================

A pipe with no bytes does not mean the guest did not boot. It can mean the
reader is wrong, the guest targets video only, or the kernel lost the
serial console. Confirm a boot with the guest's screen or a known-good
reader before you conclude the guest failed.

See also
========

* :doc:`/recipes/build-an-image` for building the bootable ISO.
* :doc:`/concepts/image` for what the image carries.

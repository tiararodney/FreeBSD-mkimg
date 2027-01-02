.. _howto-hyperv-serial:

###########################
Read a Hyper-V serial pipe
###########################

By default, you'd probably be debugging a Hyper-V VM via the video console. My
personal experience is, that it is very tedious (not mentioning the dread when
the keymap is not yet correctly set). So instead, I am using serial pipes, so
that I can access the serial console of guest VMs directly.

Here's a quick How-To for doing that.

Assign the pipe first
=====================

Set the COM port on the guest before you power it on.

Generation 2 guests do not show COM ports in the Hyper-V Manager window, so
set it in PowerShell:

.. code-block:: powershell

    Set-VMComPort -VMName <vm> -Number 1 -Path '\\.\pipe\<name>'

> Power-cycle the guest after you change the serial setting. A change made to a
> running guest does not take effect.

Open the pipe duplex
====================

Hyper-V creates the pipe with read and write access. A client that opens
it read-only fails to connect. Open it ``InOut``:

.. code-block:: powershell

    $p = New-Object System.IO.Pipes.NamedPipeClientStream(
        '.', '<name>', [System.IO.Pipes.PipeDirection]::InOut)
    $p.Connect(20000)

Read raw bytes
==============

``StreamReader.Peek()`` does not reliably report incoming bytes on a
named pipe, and ``ReadLine()`` blocks until a newline arrives. A console
stream has no newlines at the start, so it hangs. Read raw bytes instead:

.. code-block:: powershell

    $buf = New-Object byte[] 8192
    $n = $p.Read($buf, 0, $buf.Length)     # blocks until bytes arrive
    [Text.Encoding]::ASCII.GetString($buf, 0, $n)

Write raw bytes
===============

Do not mix ``Out-File`` and ``AppendAllText``. ``Out-File`` writes UTF-16LE and
``AppendAllText`` writes UTF-8; a file with both is read back as one encoding
and the serial text turns to junk that might break your console... Write raw
bytes with a ``FileStream`` and open it with ``FileShare.ReadWrite`` so you can
read the log while the reader runs:

.. code-block:: powershell

    $fs = [System.IO.File]::Open('C:\serial.log',
        [System.IO.FileMode]::Create, [System.IO.FileAccess]::Write,
        [System.IO.FileShare]::ReadWrite)
    $fs.Write($buf, 0, $n)      # raw bytes, no string conversion
    $fs.Flush()

Connect AFTER the guest starts
==============================

The guest's worker process (``vmwp.exe``) creates the pipe when the guest
powers on. A client that connects before the pipe exists gets a semaphore
timeout. Start the reader first and let it retry-connect, then start the
guest: the reader is waiting when the pipe appears and captures the boot
from the start.

One client only
===============

The pipe accepts one client. A reader that is still running holds it, and
the next connect fails with a semaphore timeout. An SSH session that ends
can leave a ``powershell.exe`` reader behind. Kill stray readers before you
connect again:

.. code-block:: powershell

    Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" |
        Where-Object { $_.CommandLine -match 'reader' } |
        ForEach-Object { Stop-Process -Id $_.ProcessId -Force }

A script that sets ``$ErrorActionPreference = "SilentlyContinue"`` hides
the connect and read errors that explain a silent pipe. Leave it at
``Continue`` while you debug.

A pipe with no bytes does not mean the guest did not boot. It can mean the
reader is wrong, the guest targets video only, or the kernel lost the
serial console. Confirm a boot with the guest's screen or a known-good
reader before you conclude the guest failed.

Run the reader detached
=======================

A reader started inside an SSH session dies when the session ends. Start it
detached so it survives, and let it retry-connect while the guest starts:

.. code-block:: powershell

    Invoke-CimMethod -ClassName Win32_Process -MethodName Create -Arguments @{
        CommandLine = 'powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\reader.ps1'
    }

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

> Read more in the [FreeBSD Wiki](https://wiki.freebsd.org/SerialConsole).

Match the framing on the client: 115200, 8 data bits, no parity, one stop
bit. A terminal client such as PuTTY works:

.. code-block:: text

    putty.exe -serial \\.\pipe\<name> -sercfg 115200,8,N,1,N

Pipe Reader Example
===================

Here's a reader implementation, that I've been using for debugging, that
retry-connects, writes raw bytes, and survives a disconnect:

.. code-block:: powershell

    $log = 'C:\serial.log'
    $fs = [System.IO.File]::Open($log, [System.IO.FileMode]::Create,
        [System.IO.FileAccess]::Write, [System.IO.FileShare]::ReadWrite)
    $connected = $false
    for ($i = 0; $i -lt 120; $i++) {
        $p = New-Object System.IO.Pipes.NamedPipeClientStream(
            '.', '<name>', [System.IO.Pipes.PipeDirection]::InOut)
        try { $p.Connect(2000); $connected = $true; break }
        catch { Start-Sleep -Milliseconds 500 }
    }
    if (-not $connected) { $fs.Close(); exit }
    $buf = New-Object byte[] 8192
    while ($true) {
        $n = $p.Read($buf, 0, $buf.Length)
        if ($n -gt 0) { $fs.Write($buf, 0, $n); $fs.Flush() }
    }

See also
========

* :doc:`/recipes/build-an-image` for building the bootable ISO.
* :doc:`/recipes/hyperv-installation` for the full Hyper-V install flow.
* :doc:`/concepts/image` for what the image carries.

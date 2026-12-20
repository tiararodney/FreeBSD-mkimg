.. _howto-audio:

##########
Audio cues
##########

At each stage the installer beeps. When no console is present, the beeps
tell you the install state. Four cues exist: started, success, failure,
and goodbye.

The tool is ``beepbox``. The build adds it to the image. See
:doc:`/reference/pipeline`.

How cues work
=============

At each stage the ``installer`` entry point calls ``beepbox`` by absolute
path. On the first beep the hook's ``beep()`` helper loads the audio
modules. With no audio backend present, the beep stays silent. It does not stop the install.

Silent beeps
============

Two things make the beeps sound. Check both.

Absolute path
-------------

The hook calls ``beepbox`` by absolute path. ``/etc/rc`` sets a ``PATH``
that does not include ``/usr/local/bin``. A bare ``beepbox`` lookup fails.
The beep is skipped. Always use the full path.

Audio backend
-------------

Force the OSS backend in the hook. By default ``beepbox`` prefers the
piezo, which is silent in a VM (no PC speaker). The OSS backend plays
through the sound card instead.

Do not use the interactive flag in the hook. It needs a terminal.

Hear the beeps in bhyve
=======================

Attach the HDA device. Back it with the host audio device.

.. code-block:: sh

    sudo bhyve ... -s 3:0,hda,play=/dev/dsp0 ...

The guest picks up the emulated sound card. ``beepbox`` plays the cues.
See :doc:`/recipes/bhyve-installation`.

Hear the beeps on bare metal
============================

On real hardware, the piezo path works. The image ships ``speaker.ko`` and
``/dev/speaker``. The sound-card path also works if the machine has audio.
See :doc:`/recipes/baremetal-installation`.

FreeBSD-mkimg is a toolchain for generating custom FreeBSD installer images.
*mkimg* stands for *make image*.

It is my FreeBSD installer bootstrap, for building tiny or large installer
images, for attended or unattended, headless or headed, offline or online
installations, with both UEFI and BIOS boot support, as GPT and cd9660 images,
and `bsdinstall` and `nuage-init` as VIPs (very important programs). There are
many more knobs to turn.

It's an alternative to the [mfsbsd](https://mfsbsd.vx.sk/) workflow,
described in the [Remote Installation FreeBSD
article](https://docs.freebsd.org/en/articles/remote-install/).

It follows the new package-based installation practices, is unopinionated on the
image shape and mainly provides mechanisms: It's BSD Make with a little GNU
Autoconf, POSIX shell scripts and some m4 templates sprinkled in...

The defaults configured are the minimum viable setup for bootstrapping an
installer for a complete world installation via `bsdinstall` and `nuage-init`.
Highly specialized installer images may go well below 100 MB.

It might also come in handy for studying the image build process, I tried my
best to be as explicit as possible, so very little magic (no Makefile sentinel
target kung-fu)...

It's probably obvious, but the disclaimer is, that you need a FreeBSD
installation to use it... But if that prerequisite is met, it's basically just:

```sh
sudo sh -c './configure && make diskimage'
```

> Needs to be executed as `root`, because it's doing memory disk management,
> mounting, and creating a filesystem, but everything is contained within the
> repository root.

The disk image is under `dist/`.

| Package Source   | Image Size  |
|------------------|-------------|
| online           | 283 MB      |
| offline          | 373 MB      |

| Cache state | Build Duration                        |
|-------------|---------------------------------------|
| cold        | ~145 s (135 s ISO fetch + 10 s build) |
| warm        | ~10 s                                 |

> I'm on LTE and a 10 year old Thinkpad, so don't take these numbers as
> representative...


After that, just [configure your installation and then install](https://github.com/tiararodney/freebsd-installer-bootstrap/wiki/recipes-bhyve-installation).

Build outputs were tested on bhyve, Hyper-V and QEMU/KVM successfully.

[Read the rest of the Wiki](https://github.com/tiararodney/freebsd-installer-bootstrap/wiki),  for a
deep-dive into all the knobs and quirks.

[Bug reports and Wiki suggestions](https://github.com/tiararodney/freebsd-installer-bootstrap/issues)
are welcome. For enhancements, please fork, but refrain from pull requests.

Licensed under FreeBSD license (see [LICENSE](LICENSE)).

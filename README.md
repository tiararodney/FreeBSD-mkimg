My FreeBSD installer bootstrap, for building tiny or large installer images, for
attended or unattended, headless or headed, offline or online installations with
both UEFI and BIOS boot support. Many, many more knobs to turn...

It's an attempt to an alternative for the [mfsbsd](https://mfsbsd.vx.sk/) workflow,
described in the [Remote Installation FreeBSD
article](https://docs.freebsd.org/en/articles/remote-install/)..

It follows the new package-based installation practices, is unopinionated on the
image shape and mainly provides mechanisms: It's BSD Make with a little GNU
Autoconf, POSIX shell scripts and some m4 templates sprinkled in...

It might also come in handy for studying the image build process, I tried my
best to be as explicit as possible, so very little magic (no Makefile sentinel
target kung-fu)...

It's probably obvious, but the disclaimer is, that you need a FreeBSD
installation to use it... But if that prerequisite is met, it's basically just:

```sh
./configure && sudo make diskimage
```

The disk image is under `dist/.

| Build | Image | Notes |
|-------|-------|-------|
| online | 283 MB | no repo in the image |
| offline | 373 MB | ~89 MB `.pkg` repo baked in |

| Build time | Elapsed |
|------------|---------|
| cold (empty `.cache/`, re-fetch ISO) | ~145 s (135 s fetch + 10 s build) |
| warm (`.cache/` present) | ~10 s |

> The defaults configured are the minimum viable dependencies for bootstrapping
> an installer for a complete world installation via bsdinstall and nuageinit.
> Highly specialized installer images may go well below 100 MB...

After that, just [configure your installation and then install](https://github.com/tiararodney/freebsd-installer-bootstrap/wiki/recipes-bhyve-installation).

[Read the rest of the Wiki](https://github.com/tiararodney/freebsd-installer-bootstrap/wiki),  for a
deep-dive into all the knobs and quirks.

[Bug reports and Wiki suggestions](https://github.com/tiararodney/freebsd-installer-bootstrap/issues)
are welcome. For enhancements, please fork, but refrain from pull requests.

Licensed under FreeBSD license (see [LICENSE](LICENSE)).

My FreeBSD installer bootstrap, for building tiny or large installer images, for
attended or unattended, headless or headed, offline or online installations with
both UEFI and BIOS boot support. Many, many more knobs to turn...

It's an attempt to an alternative for the [mfsbsd](https://mfsbsd.vx.sk/) workflow,
described in the [Remote Installation FreeBSD
article](https://docs.freebsd.org/en/articles/remote-install/)..

It follows the new package-based installation practices, is unopinionated on the
image shape and mainly provides mechanisms: It's BSD Make with a little GNU
Autoconf, m4 templates and POSIX shell scripts...

It might also come in handy for studying the image build process, I tried my
best to be as explicit as possible, so very little magic (no Makefile sentinel
target kung-fu)...

It's probably obvious, but the disclaimer is, that you need a FreeBSD
installation to use it... But if that prerequisite is met, it's basically just:

```sh
./configure --with-iso-from-url=https://download.freebsd.org/releases/ISO-IMAGES/15.2/FreeBSD-15.2-RELEASE-amd64-disc1.iso.xz
sudo make diskimage # -> dist/FreeBSD-<ver>-<arch>.img
```

| Build | Image | Notes |
|-------|-------|-------|
| online (`OFFLINE_PACKAGES=`) | **283 MB** | no repo in the image |
| offline (`OFFLINE_PACKAGES=<set>`) | **373 MB** | ~89 MB `.pkg` repo baked in |

| Build time | Elapsed |
|------------|---------|
| cold (empty `.cache/`, re-fetch ISO) | **~145 s** (135 s fetch + 10 s build) |
| warm (`.cache/` present) | **~10 s** |

> Numbers are from a build on an i7 Thinkpad X270 (warm cache unless
noted). An online install keeps no package repo in the image, so it stays small.
An offline install bakes the `.pkg` repo in, which is the bulk of the
difference. The cold time is dominated by the one-time ISO download and
decompress.  Once `.cache/` is warm, a rebuild is a few seconds.

> Set `OFFLINE_PACKAGES=` empty in `.env` for the online image, or keep the
package set for an offline one. The build chain is the same either way.

[Read the Wiki](https://github.com/tiararodney/freebsd-installer-bootstrap/wiki)
for a deep-dive into all the knobs and quirks.

Licensed under FreeBSD license (see [LICENSE](LICENSE))

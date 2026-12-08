# meta-lex

Everything that turns a stock [Calculinux](https://github.com/Calculinux/meta-calculinux)
install into **lex**: a PicoCalc with a Luckfox Lyra, two USB hubs, WiFi and
Bluetooth. Named after Lex Murphy: *"It's a UNIX system! I know this!"*

- **A Yocto layer** with recipes Calculinux does not ship, or ships built
  differently.
- **An opkg feed** of those packages, published on GitHub Pages.

lex's own configuration (users, settings, applications) lives in a separate
private repository that uses this feed.

## Using the feed

On a Calculinux device:

```sh
echo 'src/gz lex-cortexa7t2hf-neon-vfpv4 https://sa6anw.github.io/meta-lex/cortexa7t2hf-neon-vfpv4' |
    sudo tee /etc/opkg/lex-feed.conf
sudo opkg update
```


| Package | Why |
|---|---|
| `ffmpeg` | Calculinux's ffmpeg plus TLS, so tyt can stream over HTTPS |
| `rage`, `age-plugin-yubikey`, `pcsc-lite`, `ccid` | YubiKey-encrypted secrets (tyk) |
| `wireguard-tools` | `wg` and `wg-quick` |
| `bluealsa` | Bluetooth audio |
| `joe` | Joe's Own Editor |
| `rtl-433`, `rtl-sdr` | RTL-SDR receivers |

`lyra-term` (framebuffer font renderer, proof of concept) and `libtsm` are
here as well but are not built by default.

## Building

Builds run in Calculinux's own KAS container (Docker or Podman). Expected
layout:

    lex/
    ├── meta-calculinux/   git clone https://github.com/Calculinux/meta-calculinux
    └── meta-lex/          this repository

```sh
./build.sh          # bitbake everything in packages.conf, then generate feed/
./publish-feed.sh   # force-push feed/ to gh-pages
```

- `packages.conf` lists the recipes to build. Every package built from them
  goes into the feed, even when the official feed has a package with the
  same name. Their dependencies are added only when the official feed lacks
  them.
- `build/` is the persistent BitBake build (tens of GB; sstate and downloads
  are reused between runs). `CALCULINUX_DIR` and `BUILD_DIR` override the
  defaults.
- Packages must be built against the same Calculinux release as the device
  runs, or library versions will not match.
- GitHub Pages serves the `gh-pages` branch. `publish-feed.sh` replaces it
  with a single fresh commit each time, so old IPKs do not accumulate.

## Status

- The packages in the feed run on lex.
- USB Ethernet modules (`linux-rockchip new-only`) work on Calculinux
  `ee83242` (kernel `6.1.99-rockchip-standard-r5`): an RTL8152 adapter loads
  `r8152` on hotplug and comes up as `eth0`. They must be rebuilt whenever
  Calculinux changes its kernel.

## Developed with AI

Recipes and scripts are largely written by AI assistants, guided
and reviewed by a human. Read them as you would a contribution from a capable
stranger.

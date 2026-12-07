# meta-lex

Everything that turns a stock [Calculinux](https://github.com/Calculinux/meta-calculinux)
install into **lex**: a PicoCalc with a Luckfox Lyra, two USB hubs, WiFi and
Bluetooth. Named after Lex Murphy: *"It's a UNIX system! I know this!"*

- **A Yocto layer** with recipes Calculinux does not ship, or ships built
  differently.
- **An opkg feed** of those packages, published on GitHub Pages.
- **An Ansible playbook** that sets up a freshly flashed SD card.

## Using the feed

On a Calculinux device:

```sh
echo 'src/gz lex-cortexa7t2hf-neon-vfpv4 https://sa6anw.github.io/meta-lex/cortexa7t2hf-neon-vfpv4' |
    sudo tee /etc/opkg/lex-feed.conf
sudo opkg update
```

The playbook does this for you.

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

## Setting up an SD card

1. Flash Calculinux and connect to WiFi on the device (`iwctl`).
2. Copy `ansible/secrets.example.yml` to `ansible/secrets.yml` (git-ignored)
   and fill in WiFi networks and API keys.
3. Create the user and install SSH keys:

   ```sh
   cd ansible
   ansible-playbook bootstrap.yml -e ansible_host=<ip> -e ansible_user=root -k
   ```

4. Configure everything else, now and whenever something changes:

   ```sh
   ansible-playbook site.yml -K
   ```

Roles: `base` (hostname, feeds, packages, WiFi), `user` (shell files, `~/.tui`,
SSH keys, tai config) and `apps` (lex's own applications). Run one with
`--tags user`; preview with `--check --diff`.

## Status

- The packages in the feed run on lex today; the playbook's `user` role has been
  dry-run against lex.
- Not yet tested: `bootstrap.yml` on a fresh card, the `base` role.
- tui, tai, tyt, thd and tyk are not packaged yet, so `apps` installs nothing.

## Developed with AI

Recipes, scripts and playbooks are largely written by AI assistants, guided
and reviewed by a human. Read them as you would a contribution from a capable
stranger.

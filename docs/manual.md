# Core RDK User Manual

This manual covers downloading, verifying, booting, inspecting, and building the
**Core RDK** QEMU reference image (`rdk-core` distro, `core-rdk-image`).

Core RDK is split across two repositories:

- [`s57-dev/core-rdk`](https://github.com/s57-dev/core-rdk) — Kas build
  configurations, builder `Dockerfile`, QEMU launch/packaging scripts, and CI.
- [`s57-dev/meta-core-rdk`](https://github.com/s57-dev/meta-core-rdk) — Yocto
  layer providing the `rdk-core` distro and Core-V middleware recipes (fetched
  automatically by `kas`).

---

## 1. Download and Run a Prebuilt ARM Image (`qemuarm`)

Prebuilt ARM (`qemuarm`) release archives are published on the
[GitHub Releases](https://github.com/s57-dev/core-rdk/releases) page. Each
release includes:

- `core-rdk-qemuarm-<version>.tar.gz` — kernel (`zImage`), rootfs (`ext4`,
  `tar.bz2`), package manifest, `qemuboot.conf`, and launch scripts.
- `core-rdk-qemuarm-<version>.tar.gz.sha256` — SHA-256 checksum.

### 1.1 Host prerequisites

Install QEMU for ARM (no Docker or Yocto build required):

```bash
# Ubuntu / Debian
sudo apt update && sudo apt install -y qemu-system-arm
```

For graphical mode (GTK + virgl), run on a host with an X11/Wayland desktop and
OpenGL/Mesa drivers (including `qemu-system-gui` on minimal installs).

### 1.2 Download and verify

Using `gh`:

```bash
gh release download v0.0.1 -R s57-dev/core-rdk
sha256sum -c core-rdk-qemuarm-0.0.1.tar.gz.sha256
tar -xzf core-rdk-qemuarm-0.0.1.tar.gz
cd core-rdk-qemuarm-0.0.1
```

Or with `curl`:

```bash
curl -LO https://github.com/s57-dev/core-rdk/releases/download/v0.0.1/core-rdk-qemuarm-0.0.1.tar.gz
curl -LO https://github.com/s57-dev/core-rdk/releases/download/v0.0.1/core-rdk-qemuarm-0.0.1.tar.gz.sha256
sha256sum -c core-rdk-qemuarm-0.0.1.tar.gz.sha256
tar -xzf core-rdk-qemuarm-0.0.1.tar.gz
cd core-rdk-qemuarm-0.0.1
```

### 1.3 Boot the image

**Graphical mode (GTK + virgl, 1280x720, Westeros + WPE MiniBrowser):**

```bash
./run-qemuarm.sh
```

**Headless / serial console mode (no display required):**

```bash
./run-qemuarm.sh --headless
```

Useful options for `./run-qemuarm.sh`:

| Flag | Default | Description |
|------|---------|-------------|
| `--headless` | off | Run with `-nographic` (serial console on stdio) |
| `--no-snapshot` | snapshot on | Persist disk changes to `images/core-rdk-image-qemuarm.ext4` |
| `--ssh-port <port>` | `2222` | Host port forwarded to guest SSH `:22` |
| `--mem <MB>` | `1024` | Guest RAM in MB |
| `--smp <N>` | `4` | Number of guest vCPUs |
| `--images-dir <dir>` | `./images` | Override directory containing `zImage` and `.ext4` |

To exit QEMU in headless mode, press `Ctrl-A` then `X`.

---

## 2. Accessing and Inspecting the Guest

### 2.1 SSH login

Guest SSH is forwarded to `localhost:2222` (root account, empty password via
`debug-tweaks`):

```bash
ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -p 2222 root@localhost
```

Passing `UserKnownHostsFile=/dev/null` avoids host-key warnings when booting in
default `-snapshot` mode (SSH host keys are regenerated on each ephemeral boot).

### 2.2 Checking Core RDK services

Once logged into the guest, verify the core middleware services:

```bash
cat /etc/os-release
systemctl list-units --type=service | grep -E 'westeros|wpe|dobby|rbus|iarm|mfr'
```

Expected active services on boot:

| Service | Component |
|---------|-----------|
| `westeros.service` | Westeros Wayland compositor (1280x720 on virtio-gpu) |
| `wpeframework.service` | Thunder (WPEFramework) RPC daemon |
| `wpe-demo-browser.service` | WPE MiniBrowser demo (YouTube TV) |
| `dobby.service` | RDK Dobby container daemon |
| `rbus.service` / `rbus_session_mgr.service` | RBUS IPC router & session manager |
| `iarmbusd.service` / `mfrmgr.service` | IARM bus & MFR manager |

To inspect installed packages from the host without booting, read
`images/core-rdk-image-qemuarm.manifest`.

---

## 3. Building from Source

### 3.1 Prerequisites

- Docker (current user in the `docker` group)
- Python 3 + `venv` + `kas >= 4.0`
- ~50 GB free disk space for Yocto downloads, sstate, and build tree

```bash
git clone https://github.com/s57-dev/core-rdk.git
cd core-rdk

python3 -m venv venv
source venv/bin/activate
pip install 'kas>=4.0'

docker build -t rdk-kas-builder:latest .
```

### 3.2 Build targets

```bash
export KAS_CONTAINER_IMAGE=rdk-kas-builder:latest

# ARM (default target)
kas-container build kas/core-rdk-qemuarm.yml

# x86-64 (with KVM support and x86-only kas patches)
kas-container build kas/core-rdk-qemux86-64.yml
```

Build outputs are deployed under:

- `build/tmp-glibc/deploy/images/qemuarm/`
- `build/tmp-glibc/deploy/images/qemux86-64/`

> **Note:** x86-64-only adjustments must live under `kas/patches/qemux86-64/`
> and be wired from `kas/core-rdk-qemux86-64.yml`, never committed directly
> into `meta-core-rdk`.

### 3.3 Booting from a source build workspace

Inside a built `core-rdk` workspace, use `scripts/start-qemu.sh` (which runs
Yocto's `runqemu` with GTK + virgl inside `kas-container`):

```bash
./scripts/start-qemu.sh                         # qemuarm
./scripts/start-qemu.sh --machine qemux86-64    # qemux86-64 (uses /dev/kvm when available)
```

Or launch the built `qemuarm` image directly with host QEMU:

```bash
./scripts/run-qemuarm-standalone.sh
```

### 3.4 Packaging a release archive locally

```bash
./scripts/package-qemuarm.sh --name core-rdk-qemuarm-local
```

This creates `artifacts/core-rdk-qemuarm-local.tar.gz` and
`artifacts/core-rdk-qemuarm-local.tar.gz.sha256`.

---

## 4. BOM Inspection Scripts

- `python3 scripts/map-core-v.py` — maps `docs/core-components/core-v-components.json`
  to Core recipe status (`core`, `oss-dep`, `ignored`).
- `python3 scripts/bom-in-build.py` — compares the Core-V JSON BOM against
  `meta-core-rdk/recipes-core/packagegroups/packagegroup-core-rdk.bb` (after
  `kas` has checked out `meta-core-rdk/`).

---

## 5. CI Workflows

Both workflows build `kas/core-rdk-qemuarm.yml` on a self-hosted runner with
persistent Yocto `DL_DIR` and `SSTATE_DIR` caches:

- **Build Verification** (`.github/workflows/build-verification.yml`) — triggered
  on maintainer pushes to `main` and manual `workflow_dispatch`; uploads
  `core-rdk-qemuarm-<sha>.tar.gz` and `.sha256` as workflow artifacts.
- **Nightly Build** (`.github/workflows/nightly-build.yml`) — runs daily at
  `02:00 UTC` (and manual `workflow_dispatch`); checks for commits in `core-rdk`
  or `meta-core-rdk`, uploads the artifact, tags `nightly-YYYYMMDD`, and
  publishes a GitHub Release.

For security on a public repository, self-hosted jobs do not trigger on
`pull_request`, require maintainer authorization on `ubuntu-latest`, and are
bound to the `main`-only `core-rdk-self-hosted` environment.

---

## 6. Troubleshooting

- **`opengl is not available` in graphical mode**: use `--headless` if running
  without a GPU/display, or ensure `qemu-system-gui` and host Mesa/virgl
  drivers are installed.
- **Slow `qemux86-64` boot**: ensure `/dev/kvm` is present and readable by your
  user (`kvm` group); otherwise QEMU falls back to TCG software emulation.
- **SSH `REMOTE HOST IDENTIFICATION HAS CHANGED`**: expected when using
  `-snapshot` (default); pass `-o UserKnownHostsFile=/dev/null` or boot with
  `--no-snapshot`.

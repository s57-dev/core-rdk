# RDK Core

Standalone **Core RDK** build: portable middleware on top of
OSS (poky / OpenEmbedded), authored in `meta-core-rdk`.

- Core layer: https://github.com/s57-dev/meta-core-rdk
- User manual: [docs/manual.md](docs/manual.md)
- Prebuilt ARM releases: https://github.com/s57-dev/core-rdk/releases

## Decisions

| Item | Choice |
|------|--------|
| Layer | New empty `meta-core-rdk` (recipes re-authored, not copied from RDKE) |
| Distro | `rdk-core` |
| Machine | `qemuarm` (default) or `qemux86-64` |
| BOM | Strict Core-V JSON |
| Exceptions | RDK Logger + Westeros in Core; ignore `InputOutput`; OpenSSL/BlueZ = OSS |

## Layout

```
core-rdk/
├── .github/workflows/
│   ├── build-verification.yml  # Push / PR / manual qemuarm build verification
│   └── nightly-build.yml       # Scheduled nightly qemuarm build + GitHub Release
├── Dockerfile                  # rdk-kas-builder image definition
├── container-entrypoint        # kas-container entrypoint
├── kas/
│   ├── core-rdk-qemuarm.yml
│   ├── core-rdk-qemux86-64.yml
│   ├── patches/qemux86-64/     # x86-only meta-core-rdk patches (via kas)
│   └── include/
│       ├── repos-oss.yml
│       └── repos-core.yml      # fetches meta-core-rdk (gitignored locally)
├── scripts/
│   ├── bom-in-build.py         # JSON → packagegroup inclusion report
│   ├── map-core-v.py           # JSON → BOM status table
│   ├── package-qemuarm.sh      # package qemuarm images + launch scripts
│   ├── run-qemuarm-standalone.sh # host qemu-system-arm launcher (no Docker/kas)
│   └── start-qemu.sh           # runqemu wrapper (GTK + virgl via kas)
└── docs/
    ├── bom.md                  # generated mapping
    ├── manual.md               # full download, boot, and build manual
    └── core-components/        # Core-V BOM JSON (+ schema)
```


## Prerequisites

- Docker
- Python 3 + venv + [kas](https://kas.readthedocs.io/)

```bash
python3 -m venv venv
source venv/bin/activate
pip install 'kas>=4.0'
docker build -t rdk-kas-builder:latest .
```

## Build

```bash
export KAS_CONTAINER_IMAGE=rdk-kas-builder:latest
kas-container build kas/core-rdk-qemuarm.yml      # ARM
kas-container build kas/core-rdk-qemux86-64.yml   # x86-64
```

### CI (qemuarm)

Both workflows run on a **self-hosted** runner (Docker + `rdk-kas-builder` built
from the repo `Dockerfile`) and reuse persistent `DL_DIR` / `SSTATE_DIR` caches
under `$HOME/.cache/core-rdk/` (overridable via `CORE_RDK_DL_DIR` and
`CORE_RDK_SSTATE_DIR`):

- **Build Verification** ([`.github/workflows/build-verification.yml`](.github/workflows/build-verification.yml)):
  runs on maintainer pushes to `main` (and `workflow_dispatch` on `main`, never
  on untrusted pull requests), builds `kas/core-rdk-qemuarm.yml`, and uploads
  `core-rdk-qemuarm-<sha>.tar.gz` plus its SHA-256 checksum as a workflow
  artifact.
- **Nightly Build** ([`.github/workflows/nightly-build.yml`](.github/workflows/nightly-build.yml)):
  runs daily at `02:00 UTC` (and maintainer `workflow_dispatch` on `main`),
  checks for changes in `core-rdk` or `meta-core-rdk` on `ubuntu-latest`,
  builds `kas/core-rdk-qemuarm.yml` on the self-hosted runner, uploads the
  artifact, pushes a `nightly-YYYYMMDD` annotated tag, and publishes a GitHub
  Release with the ARM archive and checksum.

x86-only changes to `meta-core-rdk` must be kas patches under
`kas/patches/qemux86-64/` (wired from `kas/core-rdk-qemux86-64.yml`), not
committed into the layer.

## Run under QEMU

After a successful build:

```bash
./scripts/start-qemu.sh                         # qemuarm GTK + virgl
./scripts/start-qemu.sh --machine qemux86-64    # x86-64
```

Guest SSH is at `localhost:2222` (root, empty password with debug-tweaks).

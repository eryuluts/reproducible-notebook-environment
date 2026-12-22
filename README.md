# <Project Title>

Self-contained R (`IRkernel`), Python (`ipykernel`), JupyterLab, and Quarto project controlled through `Makefile` and reproducible offline via `misc/env/Containerfile`.

## Prerequisites

- **Container path (no local setup):** `podman` and `zstd` (for `.tar.zst` archives)
- **Native path (Linux / WSL):** `r-base`, `python3-venv`, `make`, `curl`, `tar`, `tmux`, `build-essential`, `libzmq3-dev`, `libcurl4-openssl-dev`, `libssl-dev`, `libxml2-dev`

## Quick Start

### Offline Replay From Saved Container Archive
```bash
make container-load IMAGE_ARCHIVE=ARCHIVES/cse517-gini-image.tar.zst
make container-render
```

### Build Container Fresh & Reproduce
```bash
make container-build
make test-container   # Fast offline verification via misc/tests/test.ipynb
make container-render # Offline execution & HTML render of nb001.ipynb
make container-save   # Writes .tar.zst + .sha256 into misc/artifacts/
```

### Native Local Setup
```bash
make setup            # Builds .local/{rlib,venv,quarto,jupyter}
make test             # Verifies env, kernels, and notebook pipeline
make jup-start        # Starts JupyterLab in detached tmux and prints the URL
```

Open the printed URL in a browser or connect in VS Code (**Select Kernel -> Existing Jupyter Server...**) and select **`[cse517-gini] R`** or **`[cse517-gini] Python`**.
*(Optional: run `make kernel-register` to expose all `misc/env/kernels/*.json.tmpl` kernels to VS Code's local kernel picker.)*

## Rendering, Kernels & Freezing

All Quarto HTML settings (`embed-resources`, left outline TOC, section numbering, `output-dir: misc/artifacts`) live in `_quarto.yml`.

```bash
make render           # Render saved outputs -> misc/artifacts/<nb>-<date>.html
make render-exec      # Execute notebook via Jupyter, then render dated HTML
make preview          # Live preview -> misc/artifacts/<nb>-preview.html (localhost:4200)
make env-freeze       # Snapshot versions -> misc/env/{SYSTEM.txt,requirements.lock,r-packages.lock}
```

- **Add/remove custom kernels:** add or delete a `<name>.json.tmpl` file in `misc/env/kernels/`, then run `make kernel-register`.
- **Keep permanent outputs:** copy selected renders or image archives (`.tar.zst` + `.sha256`) from `misc/artifacts/` into `ARCHIVES/`.

## Verification & Test Scenario

Tests run in three fast layers without modifying `nb001.ipynb` or `misc/tests/test.ipynb`:

1. **`make test-env` (Environment & Kernelspecs):**
   - Verifies `IRkernel` loads from `.local/rlib`.
   - Verifies `ipykernel`, `nbconvert`, `yaml`, `numpy`, and `scipy` import from `.local/venv`.
   - Verifies `.local/quarto/bin/quarto --version` matches pinned `QUARTO_VER`.
   - Parses every rendered `.local/jupyter/kernels/*/kernel.json` and verifies each `argv[0]` binary exists on disk.
2. **`make test-nb` (End-to-End Notebook Pipeline):**
   - Executes the 2-cell fixture `misc/tests/test.ipynb` via `nbconvert` into `/tmp/test-smoke.ipynb` using the project's R kernel.
   - Renders `/tmp/test-smoke.ipynb` with local Quarto into standalone HTML, asserts the expected R output (`OK_42`) appears in the final HTML, and removes all `/tmp` scratch files on exit.
3. **`make test` & `make test-container` (Unit Tests + Offline Clean-Room Proof):**
   - `make test` runs `test-env`, `test-nb`, and every script matching `misc/tests/test_*.R` (plain `stopifnot()`) and `misc/tests/test_*.py` (plain `assert`).
   - `make test-container` builds the Podman image and executes `make test` inside it with `--network=none`, proving full offline closure in a few seconds.

## Failure Modes Prevented

| Failure Mode | Mechanism Preventing It |
| :--- | :--- |
| Host bind-mount (`-v "$PWD:/work"`) silently shadowing the container's `.local/` | `LOCAL ?= $(CURDIR)/.local` in `Makefile` + `ENV LOCAL=/opt/env` in `Containerfile` |
| Hidden network fetches during notebook execution or rendering | `--network=none` enforced on `container-render` and `test-container` |
| Quarto `KeyError: 'path'` bug when executing `IRkernel` notebooks directly | Execution (`nbconvert`) decomplected from typesetting (`quarto render`) |
| Root directory polluted by HTML or `*_files/` folders during render/preview | `_quarto.yml` (`output-dir: misc/artifacts`, `embed-resources: true`) + `--output` |
| Stale kernel directories or dangling symlinks after deleting a custom kernel | Declarative wipe-and-sync from `misc/env/kernels/*.json.tmpl` |
| Silent numerical, sorting, or hash drift across host CPUs/locales | Pinned `LC_ALL=C.UTF-8`, `OPENBLAS_NUM_THREADS=1`, `OMP_NUM_THREADS=1`, `PYTHONHASHSEED=0` |
| Bit rot or broken paths when verifying archived container images elsewhere | Basename-only `.sha256` written in `container-save` and checked in `container-load` |
| Campus/ISP port-80 HTTP firewalls blocking `%7e` Debian package URLs | GPG-verified HTTPS `apt` bootstrap over port 443 in `Containerfile` |
| Tests mutating `nb001.ipynb` or dirtying `git status` | Isolated `/tmp` execution of fixed 2-cell `misc/tests/test.ipynb` with `trap` cleanup |

## Layout

```text
.
├── Makefile          # Single entry point for setup, kernels, server, tests, render, container
├── README.md
├── _quarto.yml       # Quarto HTML & output-dir configuration
├── nb001.ipynb       # Primary notebook (override with NB=other.ipynb)
├── .gitignore
├── ARCHIVES/         # (Optional) Manually saved permanent outputs and image archives
├── misc/
│   ├── env/          # Tracked: Containerfile, containerignore, SYSTEM.txt, *.lock, kernels/*.json.tmpl
│   ├── tests/        # Tracked: fixture test.ipynb and unit tests (test_*.R, test_*.py)
│   └── artifacts/    # Ignored: dated HTML renders, previews, exported container archives
└── .local/           # Ignored: venv/, rlib/, quarto/, jupyter/
```

## Common Targets

Run `make` to print all targets. Key commands:

| Command | Action |
| :--- | :--- |
| `make setup` | Build `.local/{rlib,venv,quarto,jupyter}` |
| `make jup-start` / `jup-stop` | Start or stop project JupyterLab in `tmux` |
| `make jup-list` | Print active server URL and token |
| `make kernel-register` / `unregister` | Sync or remove VS Code user kernel symlinks |
| `make test` / `test-env` / `test-nb` | Verify local environment, notebook pipeline, and unit tests |
| `make test-container` | Offline clean-room test inside container (`--network=none`) |
| `make nb-exec` / `nb-clean` | Execute notebook top-to-bottom or clear saved outputs |
| `make render-exec` / `preview` | Execute + render dated HTML or live preview in `misc/artifacts/` |
| `make env-freeze` | Snapshot versions into `misc/env/` |
| `make container-build` / `render` | Build image and reproduce `nb001.ipynb` offline |
| `make container-save` / `load` | Export (with SHA-256) or verify & load offline OCI archive |
| `make clean` / `clean-env` | Wipe `misc/artifacts/` or wipe `.local/` + symlinks |
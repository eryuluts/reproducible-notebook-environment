# <Project Title>

Self-contained R (`IRkernel`), Python (`ipykernel`), JupyterLab, and Quarto project controlled through `Makefile` and reproducible offline via `misc/env/Containerfile`.

## Prerequisites

- **Container path (no local setup):** `podman` (or `docker` via `CONTAINER=docker`) and `zstd` (for `.tar.zst` archives)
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
make container-render
make container-save   # Writes .tar.zst + .sha256 into misc/artifacts/
```

### Native Local Setup
```bash
make setup            # Builds .local/{rlib,venv,quarto,jupyter}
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

## Layout

```text
.
├── Makefile          # Single entry point for setup, kernels, server, rendering, container
├── README.md
├── _quarto.yml       # Quarto HTML & output-dir configuration
├── nb001.ipynb       # Primary notebook (override with NB=other.ipynb)
├── .gitignore
├── .dockerignore
├── misc/
│   ├── env/          # Tracked: Containerfile, SYSTEM.txt, *.lock, kernels/*.json.tmpl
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
| `make nb-exec` / `nb-clean` | Execute notebook top-to-bottom or clear saved outputs |
| `make render-exec` / `preview` | Execute + render dated HTML or live preview in `misc/artifacts/` |
| `make env-freeze` | Snapshot versions into `misc/env/` |
| `make container-build` / `render` | Build image and reproduce offline (`--network=none`) |
| `make container-save` / `load` | Export (with SHA-256) or verify & load offline OCI archive |
| `make clean` / `clean-env` | Wipe `misc/artifacts/` or wipe `.local/` + symlinks |
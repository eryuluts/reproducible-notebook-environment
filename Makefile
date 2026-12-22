.DEFAULT_GOAL := help

# --- Project Identity & Pinned Versions ---
PROJECT       := cse517-gini
KERNEL_R      := $(PROJECT)-r
KERNEL_PY     := $(PROJECT)-py
NB            ?= nb001.ipynb
NB_STEM       := $(basename $(notdir $(NB)))
STAMP         ?= $(shell date +%Y-%m-%d)

CRAN_DATE     ?= 2026-12-21
R_REPO        := https://packagemanager.posit.co/cran/$(CRAN_DATE)
R_PKGS        := IRkernel
PY_PKGS       := jupyterlab ipykernel nbconvert pyyaml numpy scipy

QUARTO_VER    ?= 1.12.4
QUARTO_ARCH   ?= linux-amd64

# --- Directory Layout ---
MISC          := misc
ENV_DIR       := $(MISC)/env
ARTIFACTS     := $(MISC)/artifacts
LOCAL         ?= $(CURDIR)/.local
VENV          := $(LOCAL)/venv
RLIB          := $(LOCAL)/rlib
QUARTO_DIR    := $(LOCAL)/quarto
QUARTO_BIN    := $(QUARTO_DIR)/bin/quarto
JUP_DATA      := $(LOCAL)/jupyter
USER_KERNELS  := $(HOME)/.local/share/jupyter/kernels

JUP_PORT      ?= 8888
QUARTO_PORT   ?= 4200
TMUX_SESS     := jup-$(PROJECT)
IMAGE_NAME    ?= $(PROJECT):latest
CONTAINER     := podman
IMAGE_ARCHIVE ?= $(ARTIFACTS)/$(PROJECT)-image.tar.zst

LOCAL_ENV     := JUPYTER_PATH="$(JUP_DATA)" R_LIBS_USER="$(RLIB)" QUARTO_PYTHON="$(VENV)/bin/python"

# --- Kernel  ---
KERNEL_TMPLS  := $(wildcard $(ENV_DIR)/kernels/*.json.tmpl)

# --- Test Related ---
TESTS_DIR := $(MISC)/tests
TEST_NB       := $(TESTS_DIR)/tests/test.ipynb

.PHONY: help setup setup-r setup-py setup-quarto setup-kernels env-freeze \
        jup-start jup-lab jup-list jup-stop kernel-register kernel-unregister \
        nb-clean nb-exec render render-exec preview quarto-check \
        container-build container-render container-save clean clean-env \
		test test-nb test-env test-container

help: ## Show available targets
	@awk 'BEGIN {FS = ":.*## "} /^[a-zA-Z0-9_-]+:.*## / {printf "  %-18s %s\n", $$1, $$2}' $(MAKEFILE_LIST)

# --- Local Environment Setup (.local/) ---
setup: setup-r setup-py setup-quarto setup-kernels ## Build complete local stack inside .local/

setup-r: ## Install R packages into .local/rlib pinned to CRAN_DATE
	@mkdir -p "$(RLIB)"
	@R_LIBS_USER="$(RLIB)" Rscript \
	  -e 'want <- strsplit("$(R_PKGS)", " ")[[1]]' \
	  -e 'have <- rownames(installed.packages("$(RLIB)"))' \
	  -e 'miss <- setdiff(want, have)' \
	  -e 'if (length(miss)) install.packages(miss, lib="$(RLIB)", repos="$(R_REPO)")'

setup-py: ## Install JupyterLab, ipykernel, and Python packages into .local/venv
	@test -d "$(VENV)" || python3 -m venv "$(VENV)"
	@if [ -f "$(ENV_DIR)/requirements.lock" ]; then \
	  "$(VENV)/bin/pip" install -q -r "$(ENV_DIR)/requirements.lock"; \
	else \
	  "$(VENV)/bin/pip" install -q $(PY_PKGS); \
	fi

setup-quarto: ## Install pinned standalone Quarto binary into .local/quarto
	@if [ ! -x "$(QUARTO_BIN)" ] || [ "$$("$(QUARTO_BIN)" --version 2>/dev/null)" != "$(QUARTO_VER)" ]; then \
	  rm -rf "$(QUARTO_DIR)" && mkdir -p "$(QUARTO_DIR)"; \
	  curl -fsSL "https://github.com/quarto-dev/quarto-cli/releases/download/v$(QUARTO_VER)/quarto-$(QUARTO_VER)-$(QUARTO_ARCH).tar.gz" \
	    | tar -xz -C "$(QUARTO_DIR)" --strip-components=1; \
	fi

setup-kernels: ## Sync .local/jupyter/kernels/ strictly from env/kernels/*.json.tmpl
	@rm -rf "$(JUP_DATA)/kernels"
	@R_BIN="$$(command -v R)"; \
	for tmpl in $(KERNEL_TMPLS); do \
	  name="$$(basename "$$tmpl" .json.tmpl)"; \
	  dir="$(JUP_DATA)/kernels/$(PROJECT)-$$name"; \
	  mkdir -p "$$dir"; \
	  sed -e "s|@PROJECT@|$(PROJECT)|g" \
	      -e "s|@R_BIN@|$$R_BIN|g" \
	      -e "s|@RLIB@|$(RLIB)|g" \
	      -e "s|@VENV@|$(VENV)|g" \
	      -e "s|@LOCAL@|$(LOCAL)|g" \
	      "$$tmpl" > "$$dir/kernel.json"; \
	done

env-freeze: ## Snapshot OS, R, Python, and Quarto versions into env/
	@mkdir -p "$(ENV_DIR)"
	@{ \
	  echo "# Snapshot: $$(date -I)"; \
	  echo "CRAN_DATE=$(CRAN_DATE)"; \
	  echo "QUARTO_VER=$$("$(QUARTO_BIN)" --version)"; \
	  uname -srm; \
	  grep -E '^(PRETTY_NAME|VERSION_ID)=' /etc/os-release; \
	  gcc --version | head -n 1; \
	  R --version | head -n 1; \
	  "$(VENV)/bin/python" --version; \
	} > "$(ENV_DIR)/SYSTEM.txt"
	@"$(VENV)/bin/pip" freeze > "$(ENV_DIR)/requirements.lock"
	@R_LIBS_USER="$(RLIB)" Rscript \
	  -e 'ip <- installed.packages("$(RLIB)")[, c("Package","Version"), drop=FALSE]' \
	  -e 'write.table(ip, "$(ENV_DIR)/r-packages.lock", row.names=FALSE, col.names=FALSE, quote=FALSE, sep="==")'
	@echo "Froze $(ENV_DIR)/SYSTEM.txt, requirements.lock, r-packages.lock"

# --- Local Jupyter Server & VS Code Symlinks ---
jup-start: setup-kernels ## Start project's JupyterLab in detached tmux
	@tmux has-session -t "$(TMUX_SESS)" 2>/dev/null \
	  && echo "Already running in tmux '$(TMUX_SESS)'." \
	  || (tmux new-session -d -s "$(TMUX_SESS)" '$(LOCAL_ENV) "$(VENV)/bin/jupyter" lab --no-browser --port=$(JUP_PORT)' && sleep 2)
	@$(LOCAL_ENV) "$(VENV)/bin/jupyter" server list

jup-lab: setup-kernels ## Start project's JupyterLab in foreground
	$(LOCAL_ENV) "$(VENV)/bin/jupyter" lab --no-browser --port=$(JUP_PORT)

jup-list: ## Show active Jupyter server URL and token
	@$(LOCAL_ENV) "$(VENV)/bin/jupyter" server list

jup-stop: ## Stop project's JupyterLab and tmux session
	-@$(LOCAL_ENV) "$(VENV)/bin/jupyter" server stop $(JUP_PORT) 2>/dev/null || true
	-@tmux kill-session -t "$(TMUX_SESS)" 2>/dev/null || true

kernel-register: setup-kernels ## Sync user kernel symlinks strictly to env/kernels/
	@mkdir -p "$(USER_KERNELS)"
	@rm -f "$(USER_KERNELS)/$(PROJECT)-"*
	@for tmpl in $(KERNEL_TMPLS); do \
	  name="$$(basename "$$tmpl" .json.tmpl)"; \
	  ln -sfn "$(JUP_DATA)/kernels/$(PROJECT)-$$name" "$(USER_KERNELS)/$(PROJECT)-$$name"; \
	  echo "Registered: $(PROJECT)-$$name"; \
	done

kernel-unregister: ## Remove all $(PROJECT)-* kernel symlinks
	@rm -f "$(USER_KERNELS)/$(PROJECT)-"*

# --- Execution & Quarto Rendering (configured in _quarto.yml) ---
nb-clean: ## Clear saved cell outputs before git commit
	$(LOCAL_ENV) "$(VENV)/bin/python" -m nbconvert --clear-output --inplace "$(NB)"

nb-exec: setup-kernels ## Execute notebook top-to-bottom via Jupyter (nbconvert)
	$(LOCAL_ENV) "$(VENV)/bin/python" -m nbconvert --to notebook --execute --inplace "$(NB)"

render: setup-quarto ## Render dated standalone HTML into artifacts/
	$(LOCAL_ENV) "$(QUARTO_BIN)" render "$(NB)" --output "$(NB_STEM)-$(STAMP).html"

render-exec: nb-exec render ## Execute via Jupyter, then render dated HTML into artifacts/

preview: setup-quarto ## Live Quarto preview -> artifacts/<nb>-preview.html
	$(LOCAL_ENV) "$(QUARTO_BIN)" preview "$(NB)" --output "$(NB_STEM)-preview.html" --port $(QUARTO_PORT) --no-browser

quarto-check: setup-quarto ## Verify local Quarto + Jupyter + kernels
	$(LOCAL_ENV) "$(QUARTO_BIN)" check jupyter

# --- Publication Freeze ---
container-build: ## Build frozen OCI image from misc/env/Containerfile
	$(CONTAINER) build -f "$(ENV_DIR)/Containerfile" --ignorefile "$(ENV_DIR)/containerignore" -t $(IMAGE_NAME) .

container-render: ## Reproduce notebook execution & HTML offline inside container
	@mkdir -p "$(ARTIFACTS)"
	$(CONTAINER) run --rm --network=none -v "$(CURDIR):/work" -w /work $(IMAGE_NAME) make render-exec NB=$(NB)

container-save: ## Export offline OCI image archive + portable SHA-256 checksum
	@mkdir -p "$(dir $(IMAGE_ARCHIVE))"
	$(CONTAINER) save $(IMAGE_NAME) | zstd -T0 -o "$(IMAGE_ARCHIVE)"
	@cd "$(dir $(IMAGE_ARCHIVE))" && sha256sum "$(notdir $(IMAGE_ARCHIVE))" > "$(notdir $(IMAGE_ARCHIVE)).sha256"
	@echo "Saved: $(IMAGE_ARCHIVE) (+ .sha256)"

container-load: ## Verify SHA-256 checksum and load offline OCI image archive
	@cd "$(dir $(IMAGE_ARCHIVE))" && sha256sum -c "$(notdir $(IMAGE_ARCHIVE)).sha256"
	zstd -dc "$(IMAGE_ARCHIVE)" | $(CONTAINER) load

# --- Cleanup ---
clean: ## Remove generated outputs in artifacts/
	@rm -rf "$(ARTIFACTS)"

clean-env: jup-stop kernel-unregister ## Remove .local/ and kernel symlinks
	@rm -rf "$(LOCAL)"


# --- Verification & Tests ---
test-env: setup-kernels ## Smoke-test R, IRkernel, Python venv, Quarto version, and kernelspecs
	@echo "[1/4] R + IRkernel..."
	@R_LIBS_USER="$(RLIB)" Rscript -e 'stopifnot(requireNamespace("IRkernel", quietly=TRUE))'
	@echo "[2/4] Python venv..."
	@"$(VENV)/bin/python" -c 'import ipykernel, nbconvert, yaml, numpy, scipy'
	@echo "[3/4] Quarto == $(QUARTO_VER)..."
	@test "$$("$(QUARTO_BIN)" --version)" = "$(QUARTO_VER)"
	@echo "[4/4] Rendered kernel.json files..."
	@"$(VENV)/bin/python" -c 'import glob,json,os,sys; ks=sorted(glob.glob("$(JUP_DATA)/kernels/*/kernel.json")); bad=[p for p in ks if not os.path.isfile(json.load(open(p))["argv"][0])]; sys.exit("No kernels found" if not ks else ("Broken argv[0]: %s" % bad if bad else 0))'
	@echo "Environment OK."

test-nb: setup-quarto setup-kernels ## End-to-end smoke test via misc/tests/test.ipynb
	@echo "[nb] Executing & rendering $(TEST_NB)..."
	@trap 'rm -rf /tmp/test-smoke.ipynb /tmp/test-smoke.html /tmp/test-smoke_files' EXIT INT TERM; \
	$(LOCAL_ENV) "$(VENV)/bin/python" -m nbconvert --log-level=WARN --to notebook --execute "$(TEST_NB)" --output-dir /tmp --output test-smoke.ipynb && \
	$(LOCAL_ENV) "$(QUARTO_BIN)" render /tmp/test-smoke.ipynb --to html --embed-resources --quiet && \
	grep -q "OK_42" /tmp/test-smoke.html
	@echo "Notebook pipeline OK."

test: test-env test-nb ## Run env checks, notebook smoke test, and all misc/tests/test_*.{R,py}
	@for f in $(TESTS_DIR)/test_*.R; do \
	  [ -f "$$f" ] || continue; \
	  echo "Running $$f..."; \
	  R_LIBS_USER="$(RLIB)" Rscript "$$f" || exit 1; \
	done
	@for f in $(TESTS_DIR)/test_*.py; do \
	  [ -f "$$f" ] || continue; \
	  echo "Running $$f..."; \
	  "$(VENV)/bin/python" "$$f" || exit 1; \
	done
	@echo "All tests passed."

test-container: container-build ## Fast offline clean-room check inside container
	$(CONTAINER) run --rm --network=none -v "$(CURDIR):/work" -w /work $(IMAGE_NAME) make test
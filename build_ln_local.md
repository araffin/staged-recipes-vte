# Build `links_and_nodes` conda packages locally

How to build the `liblinks_and_nodes` recipe locally with rattler-build (via the
repo's `build-locally.py`, conda-forge Docker image) and upload the results to
a personal channel.

## Layout

| Path | Purpose |
|---|---|
| `recipes/links_and_nodes/recipe.yaml` | The recipe (package `liblinks_and_nodes`, built with scons) |
| `recipes/links_and_nodes/conda_build_config.yaml` | Variant matrix: python versions + extra channels |
| `build-locally.py` | Entry point: runs the conda-forge anvil Docker image, then rattler-build |
| `Makefile` | Shortcuts for build, upload, and cleaning LN build scratch |
| `build_artifacts/linux-64/` | Output: `.conda` files + `repodata.json` (a valid channel dir) |

## Make targets

```bash
make build                         # detect CPU count automatically
make build CPU_COUNT=8             # optional override
make upload                        # upload to Anaconda.org / araffin
make upload UPLOAD_TARGET=prefix   # upload to prefix.dev / links-and-nodes
make clean                         # remove LN rattler build scratch only
```

`make clean` preserves `.conda` outputs and source/dependency caches. This
keeps packages available for local testing or upload while clearing LN build
work directories.

## Prerequisites

- Docker — the build runs in `quay.io/condaforge/linux-anvil-x86_64:alma10`
  (pulled on first run, ~2 GB; later runs reuse `build_artifacts/pkg_cache`).
- Dependencies **not** on conda-forge must already be built on the `araffin`
  channel: `vte-gtk3`, `gtksourceview-gtk3`, `libstring_util`, `libtomcrypt`.
  The recipe's `conda_build_config.yaml` adds them via
  `channel_sources: "araffin,conda-forge"`.
- You must be on a branch other than `main` (`build-locally.py` refuses `main`).

## Build

```bash
./build_ln.sh
```

- `build_ln.sh` detects available processors with `nproc` (then `getconf` as a
  fallback); override with `CPU_COUNT=16 ./build_ln.sh` if needed. The scons
  build uses `-j ${CPU_COUNT}`. The script wraps the command with `script` when
  run without a TTY, because `run_docker_build.sh` hardcodes `docker run -it`.
- From a non-interactive shell (no TTY), wrap it, because
  `run_docker_build.sh` hardcodes `docker run -it`:

  ```bash
  CPU_COUNT=16 ./build_ln.sh
  ```

- Only recipes in `recipes/` are built. Recipes that also exist in `main`
  (e.g. `humming-kernels`, `example-*`) are excluded automatically.
- Move unrelated staged recipes **out of `recipes/`**, but do **not** put them
  in a new folder at the repo root: `build_all.py` scans the whole repo for
  recipe files and fails if they are not under `recipes/` or `broken-recipes/`
  (keep them in git history / another branch instead).

## Output

```
build_artifacts/linux-64/
├── liblinks_and_nodes-2.10.0-py311h..._0.conda
├── liblinks_and_nodes-2.10.0-py312h..._0.conda
├── liblinks_and_nodes-2.10.0-py313h..._0.conda
├── liblinks_and_nodes-2.10.0-py314h..._0.conda
└── repodata.json
```

Tests (python import + CLI `--help` checks) run automatically as part of the
build. To inspect a package:

```bash
python3 - <<'EOF'
import zipfile, json, subprocess
f = "build_artifacts/linux-64/liblinks_and_nodes-2.10.0-py311h..._0.conda"
z = zipfile.ZipFile(f)
inner = [n for n in z.namelist() if n.startswith("info-")][0]
open("/tmp/info.tar.zst", "wb").write(z.read(inner))
print(subprocess.check_output(
    ["tar", "--zstd", "-xOf", "/tmp/info.tar.zst", "info/index.json"]).decode())
EOF
```

## Test locally (without uploading)

`pixi add` accepts an absolute path to a local `.conda` file: the package is
installed directly and its dependencies are resolved from the manifest's
channels — no upload needed.

```bash
mkdir test-ln && cd test-ln && pixi init
# edit pixi.toml: channels = ["conda-forge", "araffin"]
# (araffin provides vte-gtk3, gtksourceview-gtk3, libstring_util, libtomcrypt)
pixi add /path/to/staged-recipes-vte/build_artifacts/linux-64/liblinks_and_nodes-2.10.0-py311h..._0.conda
pixi run python -c "import links_and_nodes"
pixi run ln_manager --help
```

Notes:

- The dependency is recorded in `pixi.toml` as
  `liblinks_and_nodes = { url = "file:///.../liblinks_and_nodes-2.10.0-py311h..._0.conda" }`.
- Pick the file matching the env's python (py311 → python 3.11, py312 → 3.12, …);
  the package pins `python_abi` accordingly.
- pixi skips post-link scripts by default (warning about
  `run-post-link-scripts`); harmless for import/CLI tests.
- The recipe writes the conda package version into the `version` files read by
  `links_and_nodes_manager` and `links_and_nodes_base`, avoiding the source
  archive's missing-`.git` version fallback. Rebuild after changing this fix;
  previously built packages keep the old files.

## Build a C++ consumer in Pixi

The conda package installs headers under `$CONDA_PREFIX/include`, `libln` under
`$CONDA_PREFIX/lib`, and a CMake package config under
`$CONDA_PREFIX/lib/cmake/liblinks_and_nodes`. Activate the Pixi environment
first (`pixi shell`), then use either example below. Both use this `main.cpp`:

```cpp
#include <ln/ln.h>

int main()
{
    return ln_get_library_version() > 0 ? 0 : 1;
}
```

### CMake

`CMakeLists.txt`:

```cmake
cmake_minimum_required(VERSION 3.16)
project(ln_consumer LANGUAGES CXX)

find_package(liblinks_and_nodes CONFIG REQUIRED)
add_executable(ln_consumer main.cpp)
target_link_libraries(ln_consumer PRIVATE liblinks_and_nodes::liblinks_and_nodes)
```

Build with:

```bash
cmake -S . -B build -DCMAKE_PREFIX_PATH="$CONDA_PREFIX"
cmake --build build
```

### Plain Make

`Makefile` (the recipe command must start with a tab):

```make
ifeq ($(CONDA_PREFIX),)
$(error Activate the Pixi environment first so CONDA_PREFIX is set)
endif

CPPFLAGS += -I$(CONDA_PREFIX)/include
LDFLAGS += -L$(CONDA_PREFIX)/lib -Wl,-rpath,$(CONDA_PREFIX)/lib
LDLIBS += -lln

ln_consumer: main.cpp
	$(CXX) $(CPPFLAGS) $(CXXFLAGS) $< -o $@ $(LDFLAGS) $(LDLIBS)
```

Build with `make`. The rpath points the executable at the active Pixi
environment's libraries when it runs.

## Python versions

The variants come from the `python` list in
`recipes/links_and_nodes/conda_build_config.yaml` (currently 3.11–3.14):

- Every version must exist in the conda-forge pinning shipped in the Docker
  image (`conda-forge-pinning`), otherwise the build fails before rattler-build
  starts with a `combine_specs` "ambiguous variant config" error. This is why
  **3.15 cannot be built yet** — it is not in the pinning.
- Rerunning the build skips variants whose inputs did not change, so adding a
  version only builds the new one.

## Updating to a new LN version

1. Get the source archive from the GitLab tag, e.g.
   `https://gitlab.com/links_and_nodes/links_and_nodes/-/archive/<ver>/links_and_nodes-<ver>.tar.gz`
   and compute its sha256 (or verify a local copy against it).
2. `recipe.yaml`: bump `context.version`, update `source.sha256`.
3. Check `pyproject.toml` in the archive for new/changed Python dependencies
   → update `requirements.run`. Keep `python` **without** a version constraint
   (conda-forge lint rule for non-noarch packages).
4. Check `SConstruct` for build-layout changes (`--subdirs` names, moved
   directories) and adapt `build.script`.
5. Verify the `about.license_file` entries still exist in the archive.
6. Rebuild.

## Lint

```bash
pixi run -e conda-smithy lint
```

Rules that matter for this recipe:

- `python` in `run` must have no version constraint (non-noarch packages).
- Use `pkgconf`, not `pkg-config`.
- Prefer `matplotlib-base` over `matplotlib` (LN's primary backend is
  `GTK3Agg`, which is included in `matplotlib-base`).

## Upload

Use the `pixi` conda plugin. **The subcommand and its options must come before
the package files** — `pixi upload <files> <subcommand> --opt ...` fails to
parse ("unexpected argument").

```bash
# anaconda.org (araffin channel)
pixi upload anaconda --owner araffin \
    build_artifacts/linux-64/liblinks_and_nodes-2.10.0-*.conda

# prefix.dev (links-and-nodes channel)
pixi upload prefix --channel links-and-nodes \
    build_artifacts/linux-64/liblinks_and_nodes-2.10.0-*.conda
```

The recipe build number is `1` because the version-file packaging fix changes
the package contents after build `0` was uploaded. `upload_ln.sh` reads the
version and build number from the recipe, selects only matching files, and
requires the destination explicitly:

```bash
./upload_ln.sh anaconda
./upload_ln.sh prefix
```

It uses `araffin` / `main` for Anaconda.org and `links-and-nodes` for prefix.dev
by default. Override with `ANACONDA_OWNER`, `ANACONDA_CHANNEL`, or
`PREFIX_CHANNEL`. Authenticate first as described below. The helper uses
`--skip-existing`, so retrying skips files already on the channel and uploads
the remaining packages. Do not use `--force` to replace build `0`; publishing
build `1` leaves the original artifact intact and gives the solver a higher
build number to select.

### Authentication

`401 Unauthorized` means no valid token (or one without write access).

**anaconda.org** — create an access token at
`https://anaconda.org/<username>/settings/access` (logged in) with the
`api:write` scope (or full API access), then:

```bash
pixi auth login anaconda.org --conda-token <TOKEN>
```

**prefix.dev** — create an API key in the prefix.dev account settings, then:

```bash
pixi auth login prefix.dev --token <KEY>
```

Or skip the keyring and pass it per invocation / via env:

```bash
pixi upload anaconda --owner araffin --api-key <TOKEN> <files>
export ANACONDA_API_KEY=<TOKEN>
export PREFIX_API_KEY=<KEY>
```

`pixi auth status` lists stored entries; a stale `*.anaconda.org` keyring entry
will cause 401s until replaced — `pixi auth logout` it and log in again.

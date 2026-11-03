# Minimal Codex container for RHEL 9 HPC

A Rocky Linux 9 image containing the Codex CLI, shell utilities, and shared
libraries for cluster-installed R and Python work. 

R and analysis Python installations are provided at launch through Apptainer binds, rather than installed in the image.

Rocky's base includes Python components used by its package manager; these are not the intended analysis environment.

## Contents

- Codex's complete standalone package, installed under `/opt/codex` and exposed
  as `/usr/local/bin/codex`. The installer currently selects the latest release;
  the initial Rocky build was tested with Codex 0.166.0.
- Git and SSH client tools, curl, wget, minimal Vim (`vim`), jq, and ripgrep (`rg`).
- Basic shell, file search, process, JSON, and archive tools, including `which`.
- RHEL 9 libraries: ICU 67, TI-RPC, serial OpenBLAS, LAPACK, and TIFF, plus dependencies.

No R installation, R packages, or compiler toolchain is added. 

## Build

Image was built as follows:

```bash
docker build --platform linux/amd64 -t mjn15/codex:rocky9-1.1 .
docker push mjn15/codex:rocky9-1.1
```

The image can be pulled from dockerhub:
```bash
module load apptainer
apptainer pull codex_rocky9-1.1.sif docker://mjn15/codex:rocky9-1.1
```

If the SIF filename changes, update `CONTAINER` in `session.conf`.

## Configure the launcher

Edit `session.conf` for your container, project, module names, and software
folders. It is trusted Bash code loaded by `launcher.sh`; do not put key values
in it. Container and project paths must be absolute.
Optional library and software folders must use absolute paths.

Slurm resources stay in the `#SBATCH` lines in `launcher.sh`, or can be supplied
as `sbatch` options. Slurm does not expand settings from `session.conf` there.

| Variable | Purpose |
| --- | --- |
| `CONTAINER` | Local SIF filename |
| `PROJECT` | Project folder exposed inside the container as `/workspace`, read-only |
| `PROJECT_READ_ONLY` | `true` (default) protects project files; `false` allows project-wide writes |
| `MODULES` | List of R/Python modules to load before launching |
| `SOFTWARE_DIRS` | List of cluster software folders, exposed at the same paths, read-only |
| `DATA_DIRS` | Optional list of data folders, exposed at the same paths, read-only |
| `R_USER_LIBRARY` | Optional folder containing user-installed R packages |
| `PYTHON_USER_BASE` | Optional Python user-package folder, often `$HOME/.local` |
| `PYTHON_VENV` | Optional virtual environment folder; use instead of `PYTHON_USER_BASE` |
| `API_KEY_VARIABLE` | Exported credential variable name; empty to use stored login |

The launcher uses `session.conf` beside the script. To use another config, edit
the `CONFIG_FILE` assignment in `launcher.sh`:

```bash
bash launcher.sh
```

Add module-specific environment overrides to the config when needed, for example
`export APPTAINERENV_R_HOME="/path/to/R"`. The draft also disables renv
auto-activation to avoid installing packages into the read-only project.

A bind makes a host folder visible inside the container. Appending a folder to
`PATH` only tells the shell where to search; it does not expose that folder.

Keep cluster software and virtual environments at their original paths because
executables and scripts can refer to absolute paths. Virtual environments may
also need the underlying module-installed Python exposed.

The launcher passes the module-adjusted `PATH` and `LD_LIBRARY_PATH` into the
clean container environment. 

### Codex settings and credentials

The setup expects an existing env variable for openai API key. Set in `session.conf`.

A good strategy is to add an export line for the API key to your `.bashrc` file in your home directory.
```bash
export UNC_AZURE_API_KEY='API key in quotes'
```

Then configure a `.codex/config.toml` file in your home directory on longleaf. This sets default model settings, the model provider, base url, and api key variable. 

For example:
```toml
model = "gpt-6.1-sol"
model_provider = "azure"
model_reasoning_effort = "low"
approvals_reviewer = "user"

[model_providers.azure]
name = "Azure OpenAI"
base_url = "{add the UNC base url}"
env_key = "UNC_AZURE_API_KEY"
wire_api = "responses"
```

On first use, the launcher copies `$HOME/.codex/config.toml` to `$PROJECT/.codex/config.toml`. 

Subsequent launches preserve that copy.

The project is read-only at `/workspace`, but its `.codex` folder is exposed
separately as writable `/codex-config`. `CODEX_HOME` points there so Codex can
save session and configuration data. 

When using git, be sure to keep `.codex/` to the analysis project's `.gitignore` to prevent exposure of secrets and sensitive session history.

## Sandboxing

The build in Codex sandbox, bubblewrap, does not work properly within a container. This is a known issue. 

As the container provides its own sandbox from the rest of the filesystem, we don't have to rely on bubblewrap, however it's important to understand how this setup differs from a default Codex agent.  

Without bubblewrap, codex will run commands and interact directly with files in the specified project direcotry **AND POTENTIALLY IN ANY OTHER PATHS BOUND INTO THE CONTAINER**

Except for software app paths which are read only.

The point of the container strategy is to keep codex away from other projects and sensitive material it may have access to on a shared compute system.

By default this setup does add some additional safe guards. Primarily, it binds the working project directory to the container as read-only (ro). But that means that in the container neither codex **nor the user** can write or delete files. In most cases that will likely be too strict. Set `PROJECT_READ_ONLY=false` in`session.conf` to allow changes throughout the project. You can still control agent permissions within codex to set how autonomous agent actions are. 

By default, `launcher.sh` does create a writable subdirectory in the project for codex and the user to write files in cases where the project is kept read-only.

## Run

To use this container setup, first make sure the image has been pulled and accessible on the filesystem.

Then simply request an interactive session and start the launcher.

```bash
bash launcher.sh
```

Inside the container:

```bash
codex
```

or to avoid warnings with failed bubblewrap...

```bash
codex r-sandbox danger-full-access
```

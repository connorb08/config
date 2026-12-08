# dotfiles

Cross-platform (macOS, Linux, Windows) workstation setup powered by **mise** (pinned tools, dotfiles, `age` encryption, 2-way autosync) and **gopass** (encrypted password store).

## Quick Start (New Machine — No Clone Needed)

### macOS / Linux
```sh
curl -fsSL https://raw.githubusercontent.com/connorb08/config/main/setup.sh | bash
```

### Unattended / Non-Interactive
```sh
curl -fsSL https://raw.githubusercontent.com/connorb08/config/main/setup.sh | \
  bash -s -- --non-interactive --all \
    --gopass-store git@github.com:connorb08/password-store.git \
    --gopass-mode join \
    --dotfiles-live-repo git@github.com:connorb08/dotfiles-live.git
```

### Windows (PowerShell)
```powershell
irm https://raw.githubusercontent.com/connorb08/config/main/setup.ps1 | iex
```

`setup.sh` installs `mise` (if missing), clones or updates this repository into `~/.dotfiles` (configurable via `DOTFILES_DIR`), installs `nushell`, and launches the **setup wizard** (`mise run setup`). When piped through `curl ... | bash`, it automatically re-attaches `/dev/tty` for interactive prompts or falls back to `--non-interactive --all` in headless environments.

> If you already have an `age` key from another machine, place it at `~/.config/mise/age.txt` (`chmod 600`) before running `setup.sh`.

## Architecture

1. **`connorb08/config` (public, checked out at `~/.dotfiles`)**:
   - Manages pinned CLI tools (`tools.toml` + `mise.lock`), global `~/.config/mise/config.toml`, OS packages, colour palettes (`palette.toml` + `templates/`), shared shell configs (Bash, Zsh, Fish, Nushell with `carapace`, `fzf`, `atuin`, `zoxide`), and the `cb` CLI/TUI.
   - Syncs itself every 10 minutes via the `dotfiles-sync` user service (`mise.sync.toml`).
2. **`connorb08/password-store` (private, optional)**:
   - Age-encrypted `gopass` password store mounted at `~/.local/share/gopass/stores/root` with `core.autosync = true`.
3. **`connorb08/dotfiles-live` (private, optional)**:
   - Configured in `~/.config/mise/config.local.toml` (`[history.origin]` + `[history.encryption]`) by the setup wizard.
   - Stores live tracked dotfiles (`mise dot track <path>`) and age-encrypted sensitive files (`mise run dotfiles:track-secret <path>`), synced in both directions by `mise-history`.

## Devsy / Dev Containers / Workspaces

For ephemeral containers and remote workspaces, this repository ships a lightweight, headless [`install.sh`](install.sh) that Devsy, DevPod, VS Code Dev Containers, and GitHub Codespaces auto-detect and run:

```sh
# One-off workspace
devsy workspace up <source> --dotfiles https://github.com/connorb08/config.git

# Or set as default across workspaces
devsy context set-options -o DOTFILES_URL=https://github.com/connorb08/config.git
```

`install.sh` installs `mise` (if missing), applies all dotfiles via `mise dot apply --force --yes`, and clones zsh/tmux plugins without `sudo`, `gopass`, or background services. Pass `--tools` (or set `DOTFILES_INSTALL_TOOLS=1`) to also install user-local CLI tools from `tools.toml`.

## Setup Wizard (Interactive & Flag-Driven)

Steps execute in canonical order, starting with **Step 1: Secrets (gopass / fnox / age)**:

1. `secrets` — installs `age`/`gopass`/`fnox`, ensures `~/.config/mise/age.txt`, writes `~/.config/mise/config.local.toml`, configures `fnox`, and runs `gopass` `init`/`join`/`sync`
2. `packages` — OS packages (`brew` / `apt` / `winget`)
3. `tools` — pinned CLI tools from `tools.toml`
4. `dotfiles` — palettes, shell aliases, plugin repos, and shared dotfiles
5. `apps` — `bat` cache, Neovim plugins, tmux plugins, Nushell autoloads, completions, pre-commit hooks, `cb` CLI
6. `sync` — writes `[history.origin]` + `[history.encryption]` to `~/.config/mise/config.local.toml` and enables `mise-history` + `dotfiles-sync` 2-way autosync services

```sh
# Interactive
mise -C ~/.dotfiles run setup

# Preview specific steps
mise -C ~/.dotfiles run setup --non-interactive --only secrets,tools,dotfiles --dry-run

# Everything except OS packages and apps
mise -C ~/.dotfiles run setup --non-interactive --skip packages,apps
```

Optional environment overrides for `setup.sh` / `setup.ps1`: `DOTFILES_DIR`, `DOTFILES_REPO`, `DOTFILES_BRANCH`, `SETUP_NON_INTERACTIVE=1`, `SETUP_ONLY`, `SETUP_SKIP`, `SETUP_GOPASS_STORE`, `SETUP_GOPASS_MODE`, `SETUP_DOTFILES_LIVE_REPO`, `SETUP_PROFILE`.

## Day-to-Day Commands

- **Add a tool**: `mise run tools:add <tool> [version]`
- **Track a live / secret dotfile**: `mise dot track <path>` / `mise run dotfiles:track-secret <path>`
- **Check dotfile sync status**: `mise dot status`
- **Resolve a 2-way sync conflict**: `mise dot conflicts` then `mise dot pull --take-remote <path>` or `--keep-local <path>`
- **Check background services**: `mise -C ~/.dotfiles -E sync bootstrap services status`
- **Regenerate themes / aliases**: `mise -C ~/.dotfiles run palette` / `mise -C ~/.dotfiles run setup:shell-aliases`
- **Install pre-commit hooks / scan for secrets**: `mise -C ~/.dotfiles run setup:hooks` / `mise -C ~/.dotfiles run secrets:scan`
- **Build & install the `cb` / `c` CLI + TUI**: `mise -C ~/.dotfiles run setup:cli` (then `cb`, `cb doctor`, `cb config edit <name>`, `cb sync`)

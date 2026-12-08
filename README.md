# config-sync

Cross-platform (macOS, Linux, Windows) workstation setup using **chezmoi** as the top-level bootstrap orchestrator and **mise** for tools, dotfiles, age encryption, and 2-way autosync.

## Division of Responsibilities

To avoid conflicts, chezmoi and mise never manage the same file:

1. **Chezmoi bootstrap layer** (`chezmoi/`, via `.chezmoiroot` — or split into its own `chezmoi-bootstrap` repo):
   - Installs `mise` (`run_once_before_00-install-mise.{sh,ps1}.tmpl`).
   - Deploys encrypted machine secrets/keys (SSH keys, etc.) using `age`.
   - Renders OS-templated `~/.config/mise/config.local.toml` with `[history.origin]` (private `dotfiles-live` repo) and `[history.encryption]` (`age` recipients).
   - Clones this repo, runs `mise bootstrap`, and enables the 2-way autosync services (`run_onchange_after_10-mise-bootstrap.{sh,ps1}.tmpl`).
2. **Mise config & tools** (this repo):
   - Manages pinned tools (`tools.toml` + `mise.lock`), global `~/.config/mise/config.toml`, system packages, setup tasks, colour palettes (`palette.toml`), and shared shell configs.
   - Syncs itself every 10 minutes via the `dotfiles-sync` service (`mise.sync.toml`).
3. **Private `dotfiles-live` repo** (configured in `[history.origin]`):
   - Stores live tracked dotfiles (`mise dot track <path>`) and age-encrypted sensitive files (`mise dot track --encrypt <path>`).
   - Synced automatically in both directions by mise's built-in `history-watch` service (`mise-history` in `mise.sync.toml`).

## First-Machine Setup

1. **Generate a shared age key** (used by both chezmoi and mise):
   ```sh
   mise run secrets:age-keygen
   ```
   Back up `~/.config/mise/age.txt` in your password manager (never commit it unencrypted).

2. **Create a private `dotfiles-live` Git repo** (e.g. `git@github.com:<you>/dotfiles-live.git`).

3. **Initialize chezmoi** (prompts for repo URLs, local checkout path — defaults to `~/.dotfiles`, age public key, and profile):
   ```sh
   chezmoi init --source ~/.dotfiles --apply
   ```
   *(If you move `chezmoi/` into a separate `chezmoi-bootstrap` repo, run `chezmoi init --apply <chezmoi-bootstrap-url>` instead.)*

4. **Encrypt SSH keys or other bootstrap secrets in chezmoi** (optional):
   ```sh
   chezmoi add --encrypt ~/.ssh/id_ed25519
   ```

5. **Track live dotfiles and sensitive files with mise**:
   ```sh
   # Plain tracked file (auto-saved & 2-way synced to private dotfiles-live)
   mise dot track ~/.config/some-app/settings.json

   # Age-encrypted tracked file (ciphertext in history, plaintext on disk)
   mise run dotfiles:track-secret ~/.config/some-app/credentials
   ```

## New Machine Bootstrap

1. Place your backed-up `~/.config/mise/age.txt` (chmod `600`).
2. Run:
   ```sh
   sh -c "$(curl -fsLS get.chezmoi.io)" -- init --apply git@github.com:connorb08/config.git
   ```
   *(On Windows PowerShell: `winget install twpayne.chezmoi; chezmoi init --apply git@github.com:connorb08/config.git`)*

Chezmoi installs `mise`, writes `~/.config/mise/config.local.toml`, clones this repo into `~/.dotfiles` (configurable via `config_dir`), installs `nushell`, and launches the **setup wizard** (`mise run setup`).

## Devsy / Dev Containers / Workspaces

This repository ships a headless, non-interactive root [`install.sh`](install.sh) that Devsy, DevPod, VS Code Dev Containers, and GitHub Codespaces automatically detect and run.

You can point Devsy directly at this Git repository (or your local `~/.dotfiles` checkout):

```sh
# One-off workspace
devsy workspace up <source> --dotfiles https://github.com/connorb08/config.git

# Or set as default across workspaces
devsy context set-options -o DOTFILES_URL=https://github.com/connorb08/config.git
```

`install.sh` installs `mise` (if missing), applies all dotfiles via `mise dot apply --force --yes` (symlinking into `~/.config/...`, `~/.tmux.conf`, and shell rc blocks), and clones lightweight zsh/tmux plugins without requiring `sudo` or interactive prompts. Pass `--tools` (or set `DOTFILES_INSTALL_TOOLS=1`) to also install user-local CLI tools from `tools.toml`.

## Setup Wizard (Interactive & Non-Interactive)

Steps always execute in canonical order, starting with **Step 1: Secrets (gopass / fnox / age)**:

1. `secrets` — installs `age`/`gopass`/`fnox`, ensures `~/.config/mise/age.txt`, configures `fnox`, and runs `gopass` `init`/`join`/`sync`
2. `packages` — OS packages (`brew` / `apt` / `winget`)
3. `tools` — pinned CLI tools from `tools.toml`
4. `dotfiles` — palettes, shell aliases, repos, and shared dotfiles
5. `apps` — `bat` cache, Neovim plugins, tmux plugins, Nushell integrations, completions
6. `sync` — enables `mise-history` + `dotfiles-sync` 2-way autosync services and connects `[history.origin]`

### Interactive mode (default)
```sh
mise run setup
```

### Non-interactive mode (flags)
```sh
# Full unattended setup
mise run setup --non-interactive --all \
  --gopass-store git@github.com:connorb08/password-store.git \
  --gopass-mode join \
  --dotfiles-live-repo git@github.com:connorb08/dotfiles-live.git

# Run only specific steps (or preview with --dry-run)
mise run setup --non-interactive --only secrets,tools,dotfiles --dry-run

# Run everything except system packages and apps
mise run setup --non-interactive --skip packages,apps
```

Headless `chezmoi init --apply` automatically runs the wizard in `--non-interactive` mode when stdin is not a TTY (or when `SETUP_NON_INTERACTIVE=1` is set; optional env overrides: `SETUP_ONLY`, `SETUP_SKIP`, `SETUP_GOPASS_MODE`).

## Day-to-Day Commands

- **Add a tool**: `mise run tools:add <tool> [version]`
- **Check dotfile sync status**: `mise dot status`
- **Resolve a 2-way sync conflict**: `mise dot conflicts` then `mise dot pull --take-remote <path>` or `--keep-local <path>`
- **Check background services**: `mise -E sync bootstrap services status`
- **Regenerate themes / aliases**: `mise run palette` / `mise run setup:shell-aliases`
- **Install pre-commit hooks / scan for secrets**: `mise run setup:hooks` / `mise run secrets:scan`
- **Build & install the `cb` / `c` CLI + TUI**: `mise run setup:cli` (then run `cb` or `c` for the TUI, `cb doctor`, `cb config list`, `cb config edit <name>`, `cb sync`)

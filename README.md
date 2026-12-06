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

3. **Initialize chezmoi** (prompts for repo URLs, age public key, and profile):
   ```sh
   chezmoi init --source ~/config-sync --apply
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

Chezmoi will install `mise`, write `~/.config/mise/config.local.toml`, clone this repo, run `mise bootstrap`, enable `mise-history` and `dotfiles-sync`, and pull your tracked live dotfiles.

## Day-to-Day Commands

- **Add a tool**: `mise run tools:add <tool> [version]`
- **Check dotfile sync status**: `mise dot status`
- **Resolve a 2-way sync conflict**: `mise dot conflicts` then `mise dot pull --take-remote <path>` or `--keep-local <path>`
- **Check background services**: `mise -E sync bootstrap services status`
- **Regenerate themes / aliases**: `mise run palette` / `mise run setup:shell-aliases`

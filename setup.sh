#!/usr/bin/env sh
# One-liner workstation bootstrap (macOS / Linux). No manual git clone needed:
#
#   curl -fsSL https://raw.githubusercontent.com/connorb08/config/main/setup.sh | bash
#
# Non-interactive / unattended example:
#   curl -fsSL https://raw.githubusercontent.com/connorb08/config/main/setup.sh | \
#     bash -s -- --non-interactive --all --gopass-mode join
#
# Environment overrides:
#   DOTFILES_DIR              Local checkout path (default: ~/.dotfiles)
#   DOTFILES_REPO             Git URL override (auto-detects SSH vs HTTPS)
#   DOTFILES_BRANCH           Preferred branch when cloning (default: main)
#   SETUP_NON_INTERACTIVE=1   Run wizard without prompts
#   SETUP_ONLY                Comma-separated steps (secrets,packages,tools,dotfiles,apps,sync)
#   SETUP_SKIP                Comma-separated steps to skip
#   SETUP_GOPASS_STORE        Private gopass store Git URL
#   SETUP_GOPASS_MODE         auto | init | join | sync | skip
#   SETUP_DOTFILES_LIVE_REPO  Private Git URL for mise dot origin
#   SETUP_PROFILE             Mise profile (default: personal)
set -eu

REPO_SLUG="connorb08/config"
DOTFILES_DIR="${DOTFILES_DIR:-$HOME/.dotfiles}"
DOTFILES_BRANCH="${DOTFILES_BRANCH:-main}"
DRY_RUN=0
NON_INTERACTIVE="${SETUP_NON_INTERACTIVE:-0}"
HAS_NON_INTERACTIVE_FLAG=0
HAS_STEP_SELECTION=0

for arg in "$@"; do
  case "$arg" in
    -h|--help)
      cat <<'EOF'
Usage: setup.sh [wizard options...]

Bootstraps a workstation in one command:
  1. Installs mise if missing
  2. Clones (or fast-forwards) the dotfiles repo into ~/.dotfiles
  3. Installs nushell and launches the setup wizard (secrets/gopass, packages,
     pinned tools, dotfiles, app setup, and 2-way autosync services)

All arguments are forwarded to `mise run setup` (e.g. --non-interactive, --all,
--only, --skip, --gopass-store, --gopass-mode, --dotfiles-live-repo, --profile,
--dry-run).
EOF
      exit 0
      ;;
    -n|--dry-run)
      DRY_RUN=1
      ;;
    -y|--non-interactive)
      NON_INTERACTIVE=1
      HAS_NON_INTERACTIVE_FLAG=1
      ;;
    --all|--only|--only=*|--skip|--skip=*)
      HAS_STEP_SELECTION=1
      ;;
  esac
done

PATH="$HOME/.local/bin:$HOME/.local/share/mise/shims:/opt/homebrew/bin:/usr/local/bin:$PATH"
export PATH

pick_repo_url() {
  if [ -n "${DOTFILES_REPO:-}" ]; then
    printf '%s\n' "$DOTFILES_REPO"
    return
  fi
  if command -v ssh >/dev/null 2>&1 && \
     ssh -o BatchMode=yes -o ConnectTimeout=5 -o StrictHostKeyChecking=accept-new -T git@github.com 2>&1 | grep -qi "successfully authenticated"; then
    printf 'git@github.com:%s.git\n' "$REPO_SLUG"
  else
    printf 'https://github.com/%s.git\n' "$REPO_SLUG"
  fi
}

# 1. Require git
if ! command -v git >/dev/null 2>&1; then
  echo "setup: git is required. Install git (or Xcode Command Line Tools on macOS) and re-run." >&2
  exit 1
fi

# 2. Ensure mise is installed
if ! command -v mise >/dev/null 2>&1; then
  if [ "$DRY_RUN" = "1" ]; then
    echo "[dry-run] install mise from https://mise.run"
  else
    echo "setup: installing mise..."
    if command -v curl >/dev/null 2>&1; then
      curl -fsSL https://mise.run | sh
    elif command -v wget >/dev/null 2>&1; then
      wget -qO- https://mise.run | sh
    else
      echo "setup: need curl or wget to install mise" >&2
      exit 1
    fi
  fi
fi

# 3. Clone or update ~/.dotfiles
USED_HTTPS=0
if [ ! -d "$DOTFILES_DIR/.git" ]; then
  if [ -e "$DOTFILES_DIR" ] && [ -n "$(ls -A "$DOTFILES_DIR" 2>/dev/null || true)" ]; then
    echo "setup: $DOTFILES_DIR exists and is not a git repo; move it aside or set DOTFILES_DIR." >&2
    exit 1
  fi
  REPO_URL=$(pick_repo_url)
  case "$REPO_URL" in
    https://*) USED_HTTPS=1 ;;
  esac
  if [ "$DRY_RUN" = "1" ]; then
    echo "[dry-run] git clone $REPO_URL $DOTFILES_DIR (branch: $DOTFILES_BRANCH)"
  else
    echo "setup: cloning $REPO_URL into $DOTFILES_DIR..."
    if ! git clone --branch "$DOTFILES_BRANCH" "$REPO_URL" "$DOTFILES_DIR" 2>/dev/null; then
      git clone "$REPO_URL" "$DOTFILES_DIR"
    fi
  fi
else
  if [ "$DRY_RUN" = "1" ]; then
    echo "[dry-run] reuse existing checkout at $DOTFILES_DIR"
  elif [ -z "$(git -C "$DOTFILES_DIR" status --porcelain 2>/dev/null || true)" ]; then
    echo "setup: updating $DOTFILES_DIR..."
    git -C "$DOTFILES_DIR" pull --ff-only >/dev/null 2>&1 || \
      echo "setup: warning: could not fast-forward $DOTFILES_DIR; continuing with local checkout" >&2
  else
    echo "setup: $DOTFILES_DIR has local changes; skipping pull"
  fi
fi

# 4. Build setup wizard arguments (--skip-tools avoids installing all 36 tools
# before the wizard even prompts or previews --dry-run).
set -- -C "$DOTFILES_DIR" run --skip-tools setup "$@"
if [ -n "${SETUP_PROFILE:-}" ]; then
  set -- "$@" --profile "$SETUP_PROFILE"
fi
if [ -n "${SETUP_GOPASS_STORE:-}" ]; then
  set -- "$@" --gopass-store "$SETUP_GOPASS_STORE"
fi
if [ -n "${SETUP_GOPASS_MODE:-}" ]; then
  set -- "$@" --gopass-mode "$SETUP_GOPASS_MODE"
fi
if [ -n "${SETUP_DOTFILES_LIVE_REPO:-}" ]; then
  set -- "$@" --dotfiles-live-repo "$SETUP_DOTFILES_LIVE_REPO"
fi
if [ -n "${SETUP_ONLY:-}" ]; then
  set -- "$@" --only "$SETUP_ONLY"
  HAS_STEP_SELECTION=1
fi
if [ -n "${SETUP_SKIP:-}" ]; then
  set -- "$@" --skip "$SETUP_SKIP"
  HAS_STEP_SELECTION=1
fi

if [ "$DRY_RUN" = "1" ] && ! command -v mise >/dev/null 2>&1; then
  echo "[dry-run] mise -C \"$DOTFILES_DIR\" install nushell"
  echo "[dry-run] mise $*"
  exit 0
fi

# 5. Trust configs & ensure nushell is installed for the wizard
MISE_TRUSTED_CONFIG_PATHS="${DOTFILES_DIR}:${HOME}/.config/mise${MISE_TRUSTED_CONFIG_PATHS:+:${MISE_TRUSTED_CONFIG_PATHS}}"
export MISE_TRUSTED_CONFIG_PATHS

if [ "$DRY_RUN" = "1" ]; then
  echo "[dry-run] mise -C \"$DOTFILES_DIR\" trust --all"
  echo "[dry-run] mise -C \"$DOTFILES_DIR\" install nushell"
  if [ -d "$DOTFILES_DIR" ] && [ -f "$DOTFILES_DIR/mise.toml" ] && command -v nu >/dev/null 2>&1; then
    mise "$@"
  else
    echo "[dry-run] mise $*"
  fi
  exit 0
fi

mise -C "$DOTFILES_DIR" trust --all >/dev/null 2>&1 || true
mise trust "$HOME/.config/mise/config.local.toml" >/dev/null 2>&1 || true

echo "setup: ensuring nushell is installed..."
mise -C "$DOTFILES_DIR" install nushell

# 6. Launch wizard (re-attach /dev/tty when piped through `curl ... | bash`)
echo "setup: launching setup wizard..."
if [ "$NON_INTERACTIVE" = "1" ] || { [ ! -t 0 ] && [ ! -r /dev/tty ]; }; then
  if [ "$HAS_NON_INTERACTIVE_FLAG" = "0" ]; then
    set -- "$@" --non-interactive
  fi
  if [ "$HAS_STEP_SELECTION" = "0" ]; then
    set -- "$@" --all
  fi
  mise "$@"
elif [ -t 0 ]; then
  mise "$@"
else
  mise "$@" </dev/tty
fi

if [ "$USED_HTTPS" = "1" ]; then
  echo ""
  echo "Note: cloned over HTTPS because GitHub SSH auth was not ready yet."
  echo "Once your SSH key is configured, switch origin to SSH so unattended dotfiles:sync can push:"
  echo "  git -C \"$DOTFILES_DIR\" remote set-url origin git@github.com:${REPO_SLUG}.git"
fi

#!/usr/bin/env sh
# Headless, idempotent dotfiles installer for Devsy, Dev Containers, DevPod,
# Codespaces, and standalone Unix machines.
#
# Usage:
#   ./install.sh              # install mise (if missing), apply dotfiles & shell/tmux plugins
#   ./install.sh --tools      # also install user-local pinned CLI tools from tools.toml
#   ./install.sh --dry-run    # preview actions without modifying files
#
# Environment overrides:
#   DOTFILES_INSTALL_TOOLS=1  # same as --tools
set -eu

REPO_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
INSTALL_TOOLS="${DOTFILES_INSTALL_TOOLS:-0}"
DRY_RUN=0

for arg in "$@"; do
  case "$arg" in
    --tools)
      INSTALL_TOOLS=1
      ;;
    --dry-run|-n)
      DRY_RUN=1
      ;;
    --help|-h)
      cat <<'EOF'
Usage: ./install.sh [--tools] [--dry-run]

Applies dotfiles from this repository using mise (non-interactive, no sudo).
Designed for Devsy, Dev Containers, DevPod, Codespaces, and standalone setups.

Options:
  --tools      Also install user-local pinned CLI tools from tools.toml
  --dry-run    Preview actions without modifying files
  -h, --help   Show this help message
EOF
      exit 0
      ;;
    *)
      echo "install.sh: unknown option: $arg" >&2
      exit 1
      ;;
  esac
done

PATH="$HOME/.local/bin:$HOME/.local/share/mise/shims:/opt/homebrew/bin:/usr/local/bin:$PATH"
export PATH

if ! command -v mise >/dev/null 2>&1; then
  if [ "$DRY_RUN" = "1" ]; then
    echo "[dry-run] install mise from https://mise.run"
    echo "[dry-run] mise -C \"$REPO_DIR\" dot apply --force --yes"
    echo "[dry-run] mise -C \"$REPO_DIR\" bootstrap --only repos --yes"
    if [ "$INSTALL_TOOLS" = "1" ]; then
      echo "[dry-run] mise -C \"$REPO_DIR\" install --yes"
    fi
    exit 0
  fi

  echo "dotfiles: installing mise..."
  if command -v curl >/dev/null 2>&1; then
    curl -fsSL https://mise.run | sh
  elif command -v wget >/dev/null 2>&1; then
    wget -qO- https://mise.run | sh
  else
    echo "dotfiles: need curl or wget to install mise" >&2
    exit 1
  fi
fi

if ! command -v mise >/dev/null 2>&1; then
  echo "dotfiles: mise installation failed or is not on PATH" >&2
  exit 1
fi

MISE_TRUSTED_CONFIG_PATHS="${REPO_DIR}:${HOME}/.config/mise${MISE_TRUSTED_CONFIG_PATHS:+:${MISE_TRUSTED_CONFIG_PATHS}}"
export MISE_TRUSTED_CONFIG_PATHS
export MISE_YES=1

if [ "$DRY_RUN" = "1" ]; then
  echo "dotfiles: dry-run applying dotfiles from $REPO_DIR..."
  mise -C "$REPO_DIR" dot apply --force --yes --dry-run
  if command -v git >/dev/null 2>&1; then
    mise -C "$REPO_DIR" bootstrap --only repos --yes --dry-run || true
  fi
  if [ "$INSTALL_TOOLS" = "1" ]; then
    echo "[dry-run] mise -C \"$REPO_DIR\" install --yes"
  fi
  if [ -f "$REPO_DIR/cli/Cargo.toml" ] && { command -v cargo >/dev/null 2>&1 || [ "$INSTALL_TOOLS" = "1" ]; }; then
    echo "[dry-run] build and install cb/c into $HOME/.local/bin"
  fi
  exit 0
fi

mise -C "$REPO_DIR" trust --all >/dev/null 2>&1 || true

echo "dotfiles: applying dotfiles from $REPO_DIR..."
mise -C "$REPO_DIR" dot apply --force --yes

# Trust the deployed global config copy so future shells never prompt.
mise trust "$HOME/.config/mise/config.toml" >/dev/null 2>&1 || true

# Clone lightweight shell/tmux plugins (best-effort so offline containers still succeed).
if command -v git >/dev/null 2>&1; then
  mise -C "$REPO_DIR" bootstrap --only repos --yes || \
    echo "dotfiles: warning: skipped plugin repo clones (offline or git error)" >&2
fi

if [ "$INSTALL_TOOLS" = "1" ]; then
  echo "dotfiles: installing pinned CLI tools (user-local)..."
  mise -C "$REPO_DIR" install --yes
fi

# Build and install the cb / c CLI into ~/.local/bin when cargo is available
# (or via mise rust@stable when --tools is requested).
if [ -f "$REPO_DIR/cli/Cargo.toml" ]; then
  if command -v cargo >/dev/null 2>&1; then
    echo "dotfiles: building and installing cb CLI..."
    if cargo build --release --manifest-path "$REPO_DIR/cli/Cargo.toml"; then
      mkdir -p "$HOME/.local/bin"
      ln -sf "$REPO_DIR/cli/target/release/cb" "$HOME/.local/bin/cb"
      ln -sf "$REPO_DIR/cli/target/release/cb" "$HOME/.local/bin/c"
    else
      echo "dotfiles: warning: skipped cb CLI build (offline or build error)" >&2
    fi
  elif [ "$INSTALL_TOOLS" = "1" ]; then
    echo "dotfiles: building and installing cb CLI (via mise rust@stable)..."
    if MISE_LOCKED=0 mise exec rust@stable -- cargo build --release --manifest-path "$REPO_DIR/cli/Cargo.toml"; then
      mkdir -p "$HOME/.local/bin"
      ln -sf "$REPO_DIR/cli/target/release/cb" "$HOME/.local/bin/cb"
      ln -sf "$REPO_DIR/cli/target/release/cb" "$HOME/.local/bin/c"
    else
      echo "dotfiles: warning: skipped cb CLI build (offline or build error)" >&2
    fi
  fi
fi

echo "dotfiles: done."

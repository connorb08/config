#!/usr/bin/env bash
set -euo pipefail

# Resolve the repository root dynamically (works for ~/src/dotfiles or bootstrap-repo)
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_DIR"

# 1. Pull any remote template updates from other machines
git pull --rebase --autostash origin main >/dev/null 2>&1 || true

# 2. Re-render all templates locally
mise dot apply

# 3. If local template files changed, commit and push back to main
if [ -n "$(git status --porcelain templates/)" ]; then
  git add templates/
  git commit -m "chore(templates): auto-sync template update"
  git push origin main
fi

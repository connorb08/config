#!/usr/bin/env bash
set -euo pipefail

if ! mise dot origin >/dev/null 2>&1; then
  mise dot origin set git@github.com:you/dotfiles.git --branch mise-history --sync sync
fi

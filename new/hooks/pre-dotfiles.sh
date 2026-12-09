#!/usr/bin/env bash
set -euo pipefail

mkdir -p ~/.config/mise/conf.d
if [[ ! -f ~/.config/mise/conf.d/tracking.toml ]]; then
  cp seed/tracking.toml ~/.config/mise/conf.d/tracking.toml
fi

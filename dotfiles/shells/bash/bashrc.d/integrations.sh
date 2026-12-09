# Completions and modern interactive integrations (carapace, fzf, atuin) require
# Bash 4+. macOS ships Bash 3.2 at /bin/bash; install Homebrew's bash (`brew install bash`)
# or run `mise bootstrap --only packages` to get Bash 5 on PATH.
export CARAPACE_BRIDGES='zsh,fish,bash,inshellisense'
if (( BASH_VERSINFO[0] >= 4 )); then
  command -v carapace >/dev/null 2>&1 && eval "$(carapace _carapace bash)"
fi

# Generated completions for tools carapace does not cover (gopass, fnox, ...).
for __dotfiles_completion in "$HOME"/.local/share/bash/completions/*.bash; do
  [ -r "$__dotfiles_completion" ] && . "$__dotfiles_completion"
done
unset __dotfiles_completion

# Load order matters: fzf before atuin so Atuin retains Ctrl+R while fzf keeps
# Ctrl+T, Alt+C, and `**` tab triggers.
if (( BASH_VERSINFO[0] >= 4 )); then
  command -v fzf >/dev/null 2>&1 && eval "$(fzf --bash)"
  # command -v atuin >/dev/null 2>&1 && eval "$(atuin init bash)"
fi

command -v zoxide >/dev/null 2>&1 && eval "$(zoxide init bash)"
command -v starship >/dev/null 2>&1 && eval "$(starship init bash)"

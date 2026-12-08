# Completions: carapace first (using eval for macOS Bash 3.2 compatibility),
# then generated completions for tools carapace does not cover (gopass, fnox, ...).
export CARAPACE_BRIDGES='zsh,fish,bash,inshellisense'
command -v carapace >/dev/null 2>&1 && eval "$(carapace _carapace bash)"

for __dotfiles_completion in "$HOME"/.local/share/bash/completions/*.bash; do
  [ -r "$__dotfiles_completion" ] && . "$__dotfiles_completion"
done
unset __dotfiles_completion

# Load order matters: fzf before atuin so Atuin retains Ctrl+R while fzf keeps
# Ctrl+T, Alt+C, and `**` tab triggers.
command -v fzf >/dev/null 2>&1 && eval "$(fzf --bash)"
command -v atuin >/dev/null 2>&1 && eval "$(atuin init bash)"
command -v zoxide >/dev/null 2>&1 && eval "$(zoxide init bash)"
command -v starship >/dev/null 2>&1 && eval "$(starship init bash)"

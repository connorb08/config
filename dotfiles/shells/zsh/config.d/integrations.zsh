# Runs after completion.zsh (compinit) and keys.zsh, and before plugins.zsh.
export CARAPACE_BRIDGES='zsh,fish,bash,inshellisense'
command -v carapace >/dev/null 2>&1 && source <(carapace _carapace zsh)

# Load order matters: fzf before atuin so Atuin retains Ctrl+R while fzf keeps
# Ctrl+T, Alt+C, and `**` tab triggers.
command -v fzf >/dev/null 2>&1 && source <(fzf --zsh)
# command -v atuin >/dev/null 2>&1 && eval "$(atuin init zsh)"
command -v zoxide >/dev/null 2>&1 && eval "$(zoxide init zsh)"
command -v starship >/dev/null 2>&1 && eval "$(starship init zsh)"

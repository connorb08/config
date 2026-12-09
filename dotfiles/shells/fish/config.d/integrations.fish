if status is-interactive
    set -gx CARAPACE_BRIDGES 'zsh,fish,bash,inshellisense'
    type -q carapace; and carapace _carapace fish | source

    # Load order matters: fzf before atuin so Atuin retains Ctrl+R while fzf keeps
    # Ctrl+T, Alt+C, and tab triggers.
    type -q fzf; and fzf --fish | source
    # type -q atuin; and atuin init fish | source
    type -q zoxide; and zoxide init fish | source
    type -q starship; and starship init fish | source
end

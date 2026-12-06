bindkey -e
autoload -Uz up-line-or-beginning-search down-line-or-beginning-search
zle -N up-line-or-beginning-search
zle -N down-line-or-beginning-search
bindkey '^[[A' up-line-or-beginning-search
bindkey '^[OA' up-line-or-beginning-search
bindkey '^[[B' down-line-or-beginning-search
bindkey '^[OB' down-line-or-beginning-search

if command -v sesh >/dev/null 2>&1; then
  _sesh_picker_widget() {
    zle -I
    sesh picker -i -d -s </dev/tty
    zle reset-prompt
  }
  zle -N _sesh_picker_widget
  bindkey '\es' _sesh_picker_widget
fi

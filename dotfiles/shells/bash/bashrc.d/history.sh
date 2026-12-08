export HISTFILE=~/.bash_history
export HISTSIZE=500000
export HISTFILESIZE=10000000
export HISTCONTROL=erasedups:ignorespace
export HISTIGNORE="ls:ll:la:cd:pwd:exit:date:clear:history"
export HISTTIMEFORMAT="%F %T "
shopt -s cmdhist
shopt -s histappend
export -n PROMPT_COMMAND
# Avoid `history -c; history -r` when Atuin is active so bash-preexec can capture
# commands reliably; still append to HISTFILE as a local backup.
if (( BASH_VERSINFO[0] >= 4 )) && command -v atuin >/dev/null 2>&1; then
  PROMPT_COMMAND="history -a${PROMPT_COMMAND:+; $PROMPT_COMMAND}"
else
  PROMPT_COMMAND="history -a; history -c; history -r${PROMPT_COMMAND:+; $PROMPT_COMMAND}"
fi

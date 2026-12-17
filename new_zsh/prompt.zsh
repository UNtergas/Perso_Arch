# The dst theme's prompt with its clock on the user@host line instead of on the right (RPROMPT).
# Why: when tmux widens a pane and shrinks it again (display-panes, zoom), the padded line holding a right prompt wraps
# into two, and every redraw then pushes the pane up one line. Goes after `source $ZSH/oh-my-zsh.sh`.
RPROMPT=''
PROMPT='%(?, ,%{$fg[red]%}FAIL%{$reset_color%}
)
%{$fg[magenta]%}%n%{$reset_color%}@%{$fg[yellow]%}%m%{$reset_color%}: %{$fg_bold[blue]%}%~%{$reset_color%}$(git_prompt_info) %{$fg[green]%}[%*]%{$reset_color%}
$(prompt_char) '

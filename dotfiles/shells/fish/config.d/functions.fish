if type -q yazi
    function y
        set -l tmp (mktemp -t "yazi-cwd.XXXXXX")
        yazi $argv --cwd-file="$tmp"
        if read -z cwd <"$tmp"; and test -n "$cwd"; and test "$cwd" != "$PWD"
            builtin cd -- "$cwd"
        end
        rm -f -- "$tmp"
    end
end

if type -q sesh
    function s --description "Pick or connect to a tmux session with sesh"
        if test (count $argv) -eq 0
            sesh picker -i -d -s
        else
            sesh connect $argv
        end
    end
    bind \es 'sesh picker -i -d -s; commandline -f repaint'
end

# fzf (Ctrl+T, Alt+C) and Atuin (Ctrl+R) keybindings are provided by ordered
# vendor/autoload scripts (30-fzf.nu before 40-atuin.nu) generated in env.nu /
# `mise run setup:nushell`.
if (which sesh | is-not-empty) {
    $env.config.keybindings ++= [
        {
            name: sesh_picker
            modifier: alt
            keycode: char_s
            mode: [emacs, vi_insert, vi_normal]
            event: {
                send: executehostcommand
                cmd: "sesh picker -i -d -s"
            }
        }
    ]
}

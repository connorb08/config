-- Key bindings.
local wezterm = require 'wezterm'
local platform = require 'platform'

local act = wezterm.action
local off = act.DisableDefaultAssignment
local maximized_windows = {}


-- SUPER is the Cmd key.
local mac_keys = {
    -- Give these back to the programs running in the terminal instead of
    -- opening tabs and panes (the same set the Ghostty config unbinds).
    { key = 't',          mods = 'SUPER',       action = off },
    { key = 'w',          mods = 'SUPER',       action = off },
    { key = 'd',          mods = 'SUPER',       action = off },
    { key = 'd',          mods = 'SUPER|SHIFT', action = off },
    { key = 'a',          mods = 'SUPER',       action = off },
    { key = '.',          mods = 'SUPER',       action = off },
    { key = 'DownArrow',  mods = 'SUPER|SHIFT', action = off },
    { key = 'r',          mods = 'CTRL|SHIFT',  action = off },

    -- New tab and close tab move to the shifted keys.
    { key = 't',          mods = 'SUPER|SHIFT', action = act.SpawnTab 'CurrentPaneDomain' },
    { key = 'w',          mods = 'SUPER|SHIFT', action = act.CloseCurrentTab { confirm = true } },

    -- Better handling

    -- Move cursor by word (Option + Left/Right)
    { key = 'LeftArrow',  mods = 'OPT',         action = act.SendKey { key = 'b', mods = 'ALT' } },
    { key = 'RightArrow', mods = 'OPT',         action = act.SendKey { key = 'f', mods = 'ALT' } },

    -- Move cursor to start/end of line (Cmd + Left/Right)
    { key = 'LeftArrow',  mods = 'CMD',         action = act.SendKey { key = 'a', mods = 'CTRL' } },
    { key = 'RightArrow', mods = 'CMD',         action = act.SendKey { key = 'e', mods = 'CTRL' } },

    -- Delete word backwards (Option + Backspace)
    { key = 'Backspace',  mods = 'OPT',         action = act.SendKey { key = 'w', mods = 'CTRL' } },

    -- Delete word forwards (Option + Delete/Fn+Backspace)
    { key = 'Delete',     mods = 'OPT',         action = act.SendKey { key = 'd', mods = 'ALT' } },

    -- Delete entire line to the left of cursor (Cmd + Backspace)
    { key = 'Backspace',  mods = 'CMD',         action = act.SendKey { key = 'u', mods = 'CTRL' } },

    -- Delete entire line to the right of cursor (Cmd + Delete/Fn+Backspace)
    { key = 'Delete',     mods = 'CMD',         action = act.SendKey { key = 'k', mods = 'CTRL' } },
    { key = 'X',          mods = 'CMD|SHIFT',   action = act.ActivateCopyMode },

    -- tmux prefix (Cmd + b). Terminals never pass Cmd through, so send the
    -- Ctrl-b prefix tmux already uses; Ctrl-b itself keeps working.
    { key = 'b',          mods = 'CMD',         action = act.SendKey { key = 'b', mods = 'CTRL' } },

    -- sesh session picker (Cmd + k): inside tmux trigger prefix+T so it opens
    -- in a tmux popup; at a local shell prompt outside tmux launch it directly.
    {
        key = 'k',
        mods = 'CMD',
        action = wezterm.action_callback(function(window, pane)
            local proc = (pane:get_foreground_process_name() or ''):match('([^/\\]+)$') or ''
            if proc == 'tmux' then
                window:perform_action(
                    act.Multiple {
                        act.SendKey { key = 'b', mods = 'CTRL' },
                        act.SendKey { key = 'T' },
                    },
                    pane
                )
            elseif proc == 'zsh' or proc == 'fish' or proc == 'nu' or proc == 'bash' then
                pane:send_text('sesh picker -i -d -s\r')
            end
        end),
    },
}
-- Panes, tmux-style: press the leader (Ctrl-a), let go, then one key. The
-- keys match tmux.conf, so the same muscle memory works with or without tmux.
-- Cmd-Left still reaches the shell as Ctrl-a (SendKey skips the leader); to
-- type a literal Ctrl-a, press it twice.
local pane_keys = {
    { key = '|', mods = 'LEADER|SHIFT', action = act.SplitHorizontal { domain = 'CurrentPaneDomain' } },
    { key = '-', mods = 'LEADER',       action = act.SplitVertical { domain = 'CurrentPaneDomain' } },
    { key = 'x', mods = 'LEADER',       action = act.CloseCurrentPane { confirm = true } },
    { key = 'z', mods = 'LEADER',       action = act.TogglePaneZoomState },
    { key = 'h', mods = 'LEADER',       action = act.ActivatePaneDirection 'Left' },
    { key = 'j', mods = 'LEADER',       action = act.ActivatePaneDirection 'Down' },
    { key = 'k', mods = 'LEADER',       action = act.ActivatePaneDirection 'Up' },
    { key = 'l', mods = 'LEADER',       action = act.ActivatePaneDirection 'Right' },
    { key = 'H', mods = 'LEADER|SHIFT', action = act.AdjustPaneSize { 'Left', 5 } },
    { key = 'J', mods = 'LEADER|SHIFT', action = act.AdjustPaneSize { 'Down', 5 } },
    { key = 'K', mods = 'LEADER|SHIFT', action = act.AdjustPaneSize { 'Up', 5 } },
    { key = 'L', mods = 'LEADER|SHIFT', action = act.AdjustPaneSize { 'Right', 5 } },
    { key = 'a', mods = 'LEADER|CTRL',  action = act.SendKey { key = 'a', mods = 'CTRL' } },
}

-- for i = 1, 9 do
--     table.insert(mac_keys, { key = tostring(i), mods = 'SUPER', action = off })
-- end

local M = {}

function M.apply_to_config(config)
    -- Option is Alt on macOS. That is WezTerm's default for the left key;
    -- this makes the right key match.
    config.send_composed_key_when_right_alt_is_pressed = false
    -- Ensure Option keys act as Meta/Alt rather than typing special characters (like ß or ∂)
    -- config.send_composed_key_when_left_alt_is_pressed = false

    config.leader = { key = 'a', mods = 'CTRL', timeout_milliseconds = 1000 }

    local keys = {}
    for _, k in ipairs(pane_keys) do table.insert(keys, k) end
    if platform.is_mac then
        for _, k in ipairs(mac_keys) do table.insert(keys, k) end
    end
    config.keys = keys
end

return M

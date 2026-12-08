-- Pane mode, tmux-style: press Hyper-a (Caps Lock-a), let go, then one key.
-- The keys match tmux.conf, so the same muscle memory works with or without
-- tmux. While the mode is open the window border turns yellow (the tab bar,
-- and so its LEADER badge, is hidden when there is only one tab). Yellow
-- matches the PREFIX badge in tmux.conf.
--
-- Hyper is Ctrl+Shift+Cmd (Karabiner); WezTerm doesn't tell left and right
-- modifiers apart. config.leader never matched that chord, so Hyper-a is an
-- ordinary binding that opens a key table instead.
--
-- Recolouring the border means setting config overrides, and every override
-- reloads the window's config, which closes any open key table. So whether
-- the mode is open is tracked here, and the table is reopened after each
-- reload until a key is pressed or the mode times out.
local wezterm = require 'wezterm'
local appearance = require 'appearance'
local theme = require 'theme'

local act = wezterm.action

local TABLE = 'pane'
local TIMEOUT_SECONDS = 1.5
local COLOR = theme.colors.ansi[4]

-- While the mode is open in a window, a number identifying that opening.
-- Kept in wezterm.GLOBAL, which survives config reloads.
local function key(window)
    return 'pane_mode_' .. window:window_id()
end

local function state(window)
    return wezterm.GLOBAL[key(window)]
end

local function set_state(window, value)
    wezterm.GLOBAL[key(window)] = value
end

local function show(window, on)
    window:set_right_status(on and wezterm.format {
        { Background = { Color = COLOR } },
        { Foreground = { Color = theme.colors.tab_bar.background } },
        { Attribute = { Intensity = 'Bold' } },
        { Text = ' LEADER ' },
    } or '')

    local overrides = window:get_config_overrides() or {}
    if (overrides.window_frame ~= nil) ~= on then
        overrides.window_frame = on and appearance.window_frame(COLOR) or nil
        window:set_config_overrides(overrides)
    end
end

local function open_table(window, pane)
    window:perform_action(act.ActivateKeyTable {
        name = TABLE,
        one_shot = true,
        replace_current = true,
        -- A fallback only; close() below ends the mode on time.
        timeout_milliseconds = math.floor(TIMEOUT_SECONDS * 1000) + 500,
    }, pane)
end

local function close(window)
    set_state(window, nil)
    show(window, false)
    window:perform_action(act.ClearKeyTableStack, window:active_pane())
end

local open = wezterm.action_callback(function(window, pane)
    local token = (wezterm.GLOBAL.pane_mode_count or 0) + 1
    wezterm.GLOBAL.pane_mode_count = token
    set_state(window, token)
    show(window, true)
    open_table(window, pane)
    wezterm.time.call_after(TIMEOUT_SECONDS, function()
        if state(window) == token then
            close(window)
        end
    end)
end)

-- Ends the mode, then runs `action`.
local function run(action)
    return wezterm.action_callback(function(window, pane)
        close(window)
        window:perform_action(action, pane)
    end)
end

local pane_table = {
    { key = '=',      mods = 'NONE',  action = run(act.SplitHorizontal { domain = 'CurrentPaneDomain' }) },
    { key = '-',      mods = 'NONE',  action = run(act.SplitVertical { domain = 'CurrentPaneDomain' }) },
    { key = 'x',      mods = 'NONE',  action = run(act.CloseCurrentPane { confirm = true }) },
    { key = 'z',      mods = 'NONE',  action = run(act.TogglePaneZoomState) },
    { key = 'h',      mods = 'NONE',  action = run(act.ActivatePaneDirection 'Left') },
    { key = 'j',      mods = 'NONE',  action = run(act.ActivatePaneDirection 'Down') },
    { key = 'k',      mods = 'NONE',  action = run(act.ActivatePaneDirection 'Up') },
    { key = 'l',      mods = 'NONE',  action = run(act.ActivatePaneDirection 'Right') },
    { key = 'H',      mods = 'SHIFT', action = run(act.AdjustPaneSize { 'Left', 5 }) },
    { key = 'J',      mods = 'SHIFT', action = run(act.AdjustPaneSize { 'Down', 5 }) },
    { key = 'K',      mods = 'SHIFT', action = run(act.AdjustPaneSize { 'Up', 5 }) },
    { key = 'L',      mods = 'SHIFT', action = run(act.AdjustPaneSize { 'Right', 5 }) },
    { key = 'Escape', mods = 'NONE',  action = run(act.Nop) },
}

wezterm.on('window-config-reloaded', function(window, pane)
    if state(window) then
        open_table(window, pane)
    end
end)

local M = {}

function M.apply_to_config(config)
    config.key_tables = config.key_tables or {}
    config.key_tables[TABLE] = pane_table

    local keys = config.keys or {}
    -- Hyper chords are matched by physical key so the Shift in Hyper can't
    -- turn the letter into a capital.
    table.insert(keys, { key = 'phys:A', mods = 'CTRL|SHIFT|SUPER', action = open })
    -- Hyper-w closes the current pane straight away (no pane mode needed).
    table.insert(keys, {
        key = 'phys:W',
        mods = 'CTRL|SHIFT|SUPER',
        action = act.CloseCurrentPane { confirm = true },
    })
    config.keys = keys
end

return M

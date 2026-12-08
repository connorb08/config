# Initial machine setup wizard (interactive and non-interactive).
#
# Step order (secrets always runs first when selected):
#   1. secrets   - age key, fnox config, gopass setup & sync/init/join
#   2. packages  - OS system packages (mise bootstrap --only packages)
#   3. tools     - pinned CLI tools from tools.toml
#   4. dotfiles  - palette, shell aliases, repos, and shared dotfiles
#   5. apps      - bat cache, Neovim plugins, tmux plugins, nushell, completions
#   6. sync      - 2-way autosync services (mise-history + dotfiles-sync) & origin
#
# Interactive:
#   nu --no-config-file scripts/setup-wizard.nu /path/to/repo
#
# Non-interactive:
#   nu --no-config-file scripts/setup-wizard.nu /path/to/repo --non-interactive \
#     --only secrets,tools,dotfiles,sync \
#     --gopass-store git@github.com:you/password-store.git \
#     --gopass-mode join \
#     --dotfiles-live-repo git@github.com:you/dotfiles-live.git

export const STEPS = [
    { id: "secrets",  label: "1. Secrets (gopass / fnox / age key & sync)" }
    { id: "packages", label: "2. System packages (brew / apt / winget)" }
    { id: "tools",    label: "3. Pinned CLI tools (tools.toml)" }
    { id: "dotfiles", label: "4. Dotfiles, palettes, aliases & repos" }
    { id: "apps",     label: "5. App setup (bat, nvim, tmux, nushell, completions, cb CLI)" }
    { id: "sync",     label: "6. 2-way autosync services & dotfiles-live origin" }
]

const VALID_GOPASS_MODES = ["auto", "init", "join", "sync", "skip"]
const DEFAULT_GOPASS_STORE = "git@github.com:connorb08/password-store.git"

# Resolve the ordered list of step IDs from --only and --skip CSV flags.
export def resolve-steps [only?: string, skip?: string] {
    let all_ids = ($STEPS | get id)
    let parse_csv = {|raw|
        if ($raw | default "" | str trim | is-empty) {
            []
        } else {
            $raw | split row "," | each {|s| $s | str trim | str lowercase } | where {|s| $s | is-not-empty }
        }
    }

    let only_list = (do $parse_csv $only)
    let skip_list = (do $parse_csv $skip)

    for id in ($only_list ++ $skip_list) {
        if $id not-in $all_ids {
            error make { msg: $"Unknown step '($id)'. Valid steps: ($all_ids | str join ', ')" }
        }
    }

    let selected = if ($only_list | is-not-empty) {
        $all_ids | where {|id| $id in $only_list }
    } else {
        $all_ids
    }
    $selected | where {|id| $id not-in $skip_list }
}

# Validate gopass mode flag.
export def validate-gopass-mode [mode: string] {
    let normalized = ($mode | str trim | str lowercase)
    if $normalized not-in $VALID_GOPASS_MODES {
        error make { msg: $"Unknown gopass mode '($mode)'. Valid modes: ($VALID_GOPASS_MODES | str join ', ')" }
    }
    $normalized
}

# Render machine-local ~/.config/mise/config.local.toml (never conflicts with
# ~/.config/mise/config.toml which is deployed from tools.toml).
export def render-mise-local-config [dotfiles_live_repo: string, age_recipient: string] {
    mut lines = [
        "# Managed by setup-wizard (machine-local mise config)."
        "# Never conflicts with ~/.config/mise/config.toml (managed by mise from tools.toml)."
        ""
        "[settings]"
        "experimental = true"
        "history.enabled = true"
        'history.sync = "sync"'
        'history.sync_interval = "5m"'
        'history.fetch_interval = "15m"'
    ]
    if ($dotfiles_live_repo | str trim | is-not-empty) {
        $lines ++= [
            ""
            "[history.origin]"
            $"url = ($dotfiles_live_repo | str trim | to json)"
        ]
    }
    if ($age_recipient | str trim | is-not-empty) {
        $lines ++= [
            ""
            "[history.encryption]"
            "recipients = ["
            $"    ($age_recipient | str trim | to json),"
            "]"
        ]
    }
    ($lines | str join "\n") + "\n"
}

def read-age-recipient [] {
    let key_path = ($nu.home-dir | path join ".config" "mise" "age.txt")
    if ($key_path | path exists) {
        let pub = (try {
            open --raw $key_path
            | lines
            | where {|l| $l =~ '^# public key:' }
            | first
            | str replace '# public key: ' ''
            | str trim
        } catch { "" })
        if ($pub | is-not-empty) { return $pub }
    }
    if (which gopass | is-not-empty) {
        let out = (^gopass age identities | complete)
        if $out.exit_code == 0 {
            let found = ($out.stdout | parse --regex '(?<key>age1[0-9a-z]+)' | get -o key.0 | default "")
            if ($found | is-not-empty) { return $found }
        }
    }
    ""
}

def read-existing-dotfiles-live [] {
    let cfg_path = ($nu.home-dir | path join ".config" "mise" "config.local.toml")
    if not ($cfg_path | path exists) { return "" }
    try {
        open $cfg_path | get -o history.origin.url | default ""
    } catch {
        ""
    }
}

def write-mise-local-config [dotfiles_live_repo: string, dry_run: bool] {
    let cfg_path = ($nu.home-dir | path join ".config" "mise" "config.local.toml")
    let effective_repo = if ($dotfiles_live_repo | str trim | is-not-empty) {
        $dotfiles_live_repo | str trim
    } else {
        read-existing-dotfiles-live
    }
    let recipient = (read-age-recipient)
    let content = (render-mise-local-config $effective_repo $recipient)
    if $dry_run {
        print $"[dry-run] write ($cfg_path) \(origin: (if ($effective_repo | is-empty) { 'none' } else { $effective_repo }), age: (if ($recipient | is-empty) { 'none' } else { 'set' })\)"
        return
    }
    mkdir ($cfg_path | path dirname)
    $content | save --force --raw $cfg_path
    ^mise trust $cfg_path | complete | ignore
    print $"mise: wrote ($cfg_path)"
}

def read-local-gopass-store [repo: path] {
    let local_file = ($repo | path join "mise.local.toml")
    if not ($local_file | path exists) { return "" }
    try {
        (open $local_file | get -o vars.gopass_store | default "")
    } catch {
        ""
    }
}

def write-local-gopass-store [repo: path, url: string, dry_run: bool] {
    if ($url | is-empty) { return }
    let local_file = ($repo | path join "mise.local.toml")
    if $dry_run {
        print $"[dry-run] write vars.gopass_store = \"($url)\" to ($local_file)"
        return
    }
    if ($local_file | path exists) {
        let existing = (open --raw $local_file)
        if ($existing =~ '(?m)^\s*gopass_store\s*=') {
            $existing
            | str replace --regex '(?m)^\s*gopass_store\s*=.*$' $'gopass_store = ($url | to json)'
            | save --force --raw $local_file
        } else if ($existing =~ '(?m)^\[vars\]\s*$') {
            $existing
            | str replace --regex '(?m)^(\[vars\]\s*)$' $"$1\ngopass_store = ($url | to json)"
            | save --force --raw $local_file
        } else {
            $"($existing | str trim)\n\n[vars]\ngopass_store = ($url | to json)\n" | save --force --raw $local_file
        }
    } else {
        $"[vars]\ngopass_store = ($url | to json)\n" | save --force --raw $local_file
    }
}

def run-cmd [label: string, args: list<string>, dry_run: bool, --allow-fail] {
    let cmd_str = ($args | str join " ")
    if $dry_run {
        print $"[dry-run] ($label): ($cmd_str)"
        return
    }
    print $"==> ($label)"
    let result = (run-external $args.0 ...($args | skip 1) | complete)
    if ($result.stdout | is-not-empty) { print ($result.stdout | str trim) }
    if ($result.stderr | is-not-empty) { print --stderr ($result.stderr | str trim) }
    if $result.exit_code != 0 and not $allow_fail {
        error make { msg: $"Command failed \(exit ($result.exit_code)\): ($cmd_str)" }
    }
}

def run-interactive-cmd [label: string, args: list<string>, dry_run: bool] {
    let cmd_str = ($args | str join " ")
    if $dry_run {
        print $"[dry-run] ($label): ($cmd_str)"
        return
    }
    print $"==> ($label)"
    run-external $args.0 ...($args | skip 1)
}

def mise-args [repo: path, profile: string, ...rest: string] {
    if ($profile | is-not-empty) and ($profile != "personal") {
        ["mise", "-C", ($repo | into string), "-E", $profile] ++ $rest
    } else {
        ["mise", "-C", ($repo | into string)] ++ $rest
    }
}

def is-gopass-mounted [] {
    if (which gopass | is-empty) { return false }
    let store = ((^gopass config mounts.path | complete).stdout | str trim)
    ($store | is-not-empty) and ($store | path expand | path join ".git" | path exists)
}

def step-secrets [repo: path, profile: string, gopass_store: string, gopass_mode: string, dry_run: bool] {
    print "\n--- Step 1: Secrets (gopass / fnox / age) ---"

    # 1. Ensure age, gopass, and fnox are installed.
    run-cmd "Install age, gopass, fnox" (mise-args $repo $profile "install" "age" "gopass" "fnox") $dry_run

    # 2. Ensure ~/.config/mise/age.txt exists for mise encryption and write ~/.config/mise/config.local.toml.
    run-cmd "Ensure age identity key" (mise-args $repo $profile "run" "secrets:age-keygen") $dry_run
    write-mise-local-config "" $dry_run

    # 3. Record gopass_store in mise.local.toml if provided.
    write-local-gopass-store $repo $gopass_store $dry_run

    # 4. Deploy fnox config dotfile and apply gopass CLI defaults.
    run-cmd "Deploy fnox config" (mise-args $repo $profile "dot" "apply" "--yes" "fnox/config.toml") $dry_run --allow-fail
    run-cmd "Configure gopass settings" (mise-args $repo $profile "run" "setup:gopass") $dry_run

    # 5. Initialize, join, or sync the gopass password store.
    let mounted = (if $dry_run { false } else { is-gopass-mounted })
    let effective_mode = if $gopass_mode == "auto" {
        if $mounted { "sync" } else { "skip" }
    } else {
        $gopass_mode
    }

    match $effective_mode {
        "init" => {
            run-interactive-cmd "Initialize gopass store" (mise-args $repo $profile "run" "gopass:init") $dry_run
        }
        "join" => {
            run-interactive-cmd "Join existing gopass store" (mise-args $repo $profile "run" "gopass:join") $dry_run
        }
        "sync" => {
            run-cmd "Sync gopass store" ["gopass", "sync"] $dry_run
        }
        "skip" => {
            print "gopass: skipped store init/join (run `mise run gopass:init` or `mise run gopass:join` later)"
        }
    }
}

def step-packages [repo: path, profile: string, dry_run: bool] {
    print "\n--- Step 2: System Packages ---"
    run-cmd "Install system packages" (mise-args $repo $profile "bootstrap" "--only" "packages") $dry_run
}

def step-tools [repo: path, profile: string, dry_run: bool] {
    print "\n--- Step 3: Pinned CLI Tools ---"
    run-cmd "Install pinned tools" (mise-args $repo $profile "bootstrap" "--only" "tools") $dry_run
}

def step-dotfiles [repo: path, profile: string, dry_run: bool] {
    print "\n--- Step 4: Dotfiles, Palettes & Aliases ---"
    run-cmd "Generate colour palettes" (mise-args $repo $profile "run" "palette") $dry_run
    run-cmd "Generate shell aliases" (mise-args $repo $profile "run" "setup:shell-aliases") $dry_run
    run-cmd "Clone repos & apply dotfiles" (mise-args $repo $profile "bootstrap" "--only" "repos,dotfiles") $dry_run
}

def step-apps [repo: path, profile: string, dry_run: bool] {
    print "\n--- Step 5: App & Shell Setup ---"
    for task in ["setup:bat", "setup:neovim", "setup:tmux", "setup:nushell", "setup:completions", "setup:hooks", "setup:cli"] {
        run-cmd $"Run ($task)" (mise-args $repo $profile "run" $task) $dry_run
    }
}

def step-sync [repo: path, dotfiles_live_repo: string, dry_run: bool] {
    print "\n--- Step 6: 2-Way Autosync Services ---"
    write-mise-local-config $dotfiles_live_repo $dry_run
    if ($dotfiles_live_repo | is-not-empty) {
        run-cmd "Connect dotfiles-live origin" ["mise", "dot", "origin", "set", "--sync", "sync", "--yes", $dotfiles_live_repo] $dry_run --allow-fail
    }
    run-cmd "Enable mise-history & dotfiles-sync services" ["mise", "-C", ($repo | into string), "-E", "sync", "bootstrap", "services", "apply"] $dry_run
    run-cmd "Sync tracked live dotfiles" ["mise", "dot", "sync", "--best-effort"] $dry_run --allow-fail
}

def prompt-with-default [prompt: string, default_val: string] {
    let hint = if ($default_val | is-not-empty) { $" [($default_val)]" } else { "" }
    let reply = (input $"($prompt)($hint): " | str trim)
    if ($reply | is-empty) { $default_val } else { $reply }
}

def main [
    repo: path                        # Path to the mise config repository
    --non-interactive (-y)            # Run without interactive prompts
    --all                             # Select all setup steps (default in non-interactive mode)
    --only: string                    # Comma-separated steps to run (secrets,packages,tools,dotfiles,apps,sync)
    --skip: string                    # Comma-separated steps to skip
    --gopass-store: string            # Git URL for the private gopass password store
    --gopass-mode: string = "auto"    # gopass action: auto, init, join, sync, or skip
    --dotfiles-live-repo: string      # Private Git URL for mise dot origin (2-way live dotfiles sync)
    --profile: string = "personal"    # Mise config profile (e.g. personal, work)
    --dry-run (-n)                    # Print the plan without executing commands
] {
    let repo = ($repo | path expand)
    mut gopass_mode_val = (validate-gopass-mode $gopass_mode)
    let existing_gopass = (read-local-gopass-store $repo)
    mut gopass_store_val = (if ($gopass_store | default "" | is-not-empty) {
        $gopass_store
    } else if ($existing_gopass | is-not-empty) {
        $existing_gopass
    } else {
        $DEFAULT_GOPASS_STORE
    })
    mut dotfiles_live_val = (if ($dotfiles_live_repo | default "" | is-not-empty) {
        $dotfiles_live_repo
    } else {
        read-existing-dotfiles-live
    })
    mut profile_val = $profile

    mut selected = if $non_interactive or $all or ($only | default "" | is-not-empty) or ($skip | default "" | is-not-empty) {
        resolve-steps $only $skip
    } else {
        print "=== Workstation Setup Wizard ==="
        print ""
        let mode_choice = (["Full setup (recommended — all 6 steps)", "Custom (choose individual steps)"] | input list "How would you like to set up this machine?")
        if $mode_choice == null {
            print "Setup cancelled."
            return
        }
        if ($mode_choice | str starts-with "Full") {
            $STEPS | get id
        } else {
            let picked = ($STEPS | input list --multi --display label "Select steps (Space to toggle, 'a' for all, Enter to confirm):")
            if ($picked | is-empty) {
                print "No steps selected. Exiting."
                return
            }
            let picked_ids = ($picked | get id)
            $STEPS | get id | where {|id| $id in $picked_ids }
        }
    }

    if ($selected | is-empty) {
        print "No steps to run."
        return
    }

    # Interactive prompts for step-specific options.
    if not $non_interactive {
        if "secrets" in $selected {
            print "\nConfigure Step 1: Secrets (gopass / fnox / age)"
            $gopass_store_val = (prompt-with-default "gopass store Git URL (blank to skip)" $gopass_store_val)
            let mounted = (is-gopass-mounted)
            let mode_options = if $mounted {
                ["sync - sync existing mounted gopass store", "skip - configure settings only", "join - clone store on a new machine", "init - create a new store (first machine)"]
            } else {
                ["join - clone existing store on a new machine", "init - create a new store (first machine)", "skip - configure settings only"]
            }
            let chosen_mode = ($mode_options | input list "gopass store action:")
            if $chosen_mode == null {
                print "Setup cancelled."
                return
            }
            $gopass_mode_val = ($chosen_mode | split row " " | first)
        }

        if "sync" in $selected {
            print "\nConfigure Step 6: 2-Way Autosync"
            $dotfiles_live_val = (prompt-with-default "Private dotfiles-live Git URL for mise dot origin (blank to keep existing)" $dotfiles_live_val)
        }

        print "\n=== Setup Plan ==="
        print $"  Steps:        ($selected | str join ' -> ')"
        print $"  Profile:      ($profile_val)"
        if "secrets" in $selected {
            print $"  gopass store: (if ($gopass_store_val | is-empty) { '(none)' } else { $gopass_store_val }) [mode: ($gopass_mode_val)]"
        }
        if "sync" in $selected and ($dotfiles_live_val | is-not-empty) {
            print $"  dotfiles-live: ($dotfiles_live_val)"
        }
        let confirm = (input "\nProceed? [Y/n]: " | str trim | str lowercase)
        if $confirm == "n" or $confirm == "no" {
            print "Setup cancelled."
            return
        }
    }

    # Always run in canonical order (secrets first).
    for step in $selected {
        match $step {
            "secrets"  => { step-secrets $repo $profile_val $gopass_store_val $gopass_mode_val $dry_run }
            "packages" => { step-packages $repo $profile_val $dry_run }
            "tools"    => { step-tools $repo $profile_val $dry_run }
            "dotfiles" => { step-dotfiles $repo $profile_val $dry_run }
            "apps"     => { step-apps $repo $profile_val $dry_run }
            "sync"     => { step-sync $repo $dotfiles_live_val $dry_run }
        }
    }

    print "\nSetup complete!"
}

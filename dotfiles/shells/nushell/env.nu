# Environment and autoload bootstrap for Nushell (loaded before config.nu and vendor/autoload).
use std/util "path add"
path add ($nu.home-dir | path join ".local" "bin")
let mise_shims = ($nu.home-dir | path join ".local" "share" "mise" "shims")
if ($mise_shims | path exists) { path add $mise_shims }
if ("/opt/homebrew/bin" | path exists) { path add "/opt/homebrew/bin" }

$env.CARAPACE_BRIDGES = "zsh,fish,bash,inshellisense"

# Ensure interactive autoload scripts exist in deterministic order so fzf loads
# before atuin (Atuin retains Ctrl+R while fzf keeps Ctrl+T and Alt+C).
# Re-run `mise run setup:nushell` to force-regenerate after upgrading tools.
if $nu.is-interactive {
    let autoload_dir = ($nu.data-dir | path join "vendor" "autoload")
    mkdir $autoload_dir

    # Clean up legacy unnumbered autoload files so nothing loads out of order.
    for legacy in ["mise.nu" "carapace.nu" "fzf.nu" "atuin.nu" "zoxide.nu" "starship.nu"] {
        let p = ($autoload_dir | path join $legacy)
        if ($p | path exists) { rm -f $p }
    }

    let integrations = [
        { file: "10-mise.nu",     bin: "mise",     args: ["activate" "nu"] }
        { file: "20-carapace.nu", bin: "carapace", args: ["_carapace" "nushell"] }
        { file: "30-fzf.nu",      bin: "fzf",      args: ["--nushell"] }
        { file: "40-atuin.nu",    bin: "atuin",    args: ["init" "nu"] }
        { file: "50-zoxide.nu",   bin: "zoxide",   args: ["init" "nushell"] }
        { file: "60-starship.nu", bin: "starship", args: ["init" "nu"] }
    ]

    for item in $integrations {
        let target = ($autoload_dir | path join $item.file)
        if (which $item.bin | is-not-empty) {
            if not ($target | path exists) {
                let out = (run-external $item.bin ...$item.args | complete)
                if $out.exit_code == 0 and ($out.stdout | is-not-empty) {
                    $out.stdout | save -f $target
                }
            }
        } else if ($target | path exists) {
            rm -f $target
        }
    }
}

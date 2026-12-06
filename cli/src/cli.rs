use clap::{Parser, Subcommand};

#[derive(Parser, Debug)]
#[command(
    name = "cb",
    bin_name = "cb",
    version,
    about = "Workstation config, dotfiles, secrets, and mise/chezmoi manager (run with no args for TUI)"
)]
pub struct Cli {
    #[command(subcommand)]
    pub command: Option<Command>,
}

#[derive(Subcommand, Debug, Clone)]
pub enum Command {
    /// Run workstation diagnostics (tools, git, age key, hooks, sync services, drift)
    Doctor,
    /// Show repo git status, sync services, and mise dotfiles status
    Status,
    /// Run a 2-way sync now (dotfiles:sync + mise dot sync)
    Sync,
    /// List, edit, diff, or apply config files (auto-regenerates palettes/aliases)
    Config {
        #[command(subcommand)]
        action: Option<ConfigAction>,
    },
    /// Manage pinned CLI tools in tools.toml
    Tools {
        #[command(subcommand)]
        action: Option<ToolsAction>,
    },
    /// Manage secrets (gitleaks scan, age keygen, encrypted tracking, gopass sync)
    Secrets {
        #[command(subcommand)]
        action: SecretsAction,
    },
    /// Launch the interactive or flag-driven initial setup wizard (`mise run setup`)
    Setup {
        /// Extra arguments forwarded to `mise run setup` (e.g. --non-interactive --only secrets)
        #[arg(trailing_var_arg = true, allow_hyphen_values = true)]
        args: Vec<String>,
    },
}

#[derive(Subcommand, Debug, Clone)]
pub enum ConfigAction {
    /// List all config shortcuts and paths
    List,
    /// Open a config file in $EDITOR and auto-regenerate derived files
    Edit {
        /// Config shortcut name (see `cb config list`)
        name: String,
    },
    /// Regenerate palettes/aliases and run `mise dot apply`
    Apply,
    /// Show git status and `mise dot diff`
    Diff,
}

#[derive(Subcommand, Debug, Clone)]
pub enum ToolsAction {
    /// List pinned tools from tools.toml
    List,
    /// Pin, lock, and install a tool (`mise run tools:add`)
    Add {
        tool: String,
        version: Option<String>,
    },
    /// Check for outdated mise tools
    Outdated,
}

#[derive(Subcommand, Debug, Clone)]
pub enum SecretsAction {
    /// Scan repository history for secrets with gitleaks
    Scan,
    /// Generate ~/.config/mise/age.txt and print the public recipient
    Keygen,
    /// Track a sensitive file in place with mise age encryption
    Track { path: String },
    /// Sync the gopass password store
    Sync,
}

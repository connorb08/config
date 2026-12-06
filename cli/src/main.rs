mod cli;
mod core;
mod tui;

use clap::Parser;
use cli::{Cli, Command, ConfigAction, SecretsAction, ToolsAction};
use std::process::ExitCode;

fn main() -> ExitCode {
    let args = Cli::parse();

    let repo = match core::find_repo_root() {
        Ok(r) => r,
        Err(e) => {
            eprintln!("error: {e}");
            return ExitCode::FAILURE;
        }
    };

    let result: Result<(), String> = match args.command {
        None => tui::run(&repo).map_err(|e| e.to_string()),
        Some(Command::Doctor) => {
            println!("{}", core::run_doctor(&repo));
            Ok(())
        }
        Some(Command::Status) => {
            println!("{}", core::run_status(&repo));
            Ok(())
        }
        Some(Command::Sync) => {
            println!("{}", core::run_sync(&repo));
            Ok(())
        }
        Some(Command::Config { action }) => match action.unwrap_or(ConfigAction::List) {
            ConfigAction::List => {
                println!("{}", core::list_configs(&repo));
                Ok(())
            }
            ConfigAction::Edit { name } => core::edit_config(&repo, &name).map(|msg| {
                println!("{msg}");
            }),
            ConfigAction::Apply => {
                println!("{}", core::apply_configs(&repo));
                Ok(())
            }
            ConfigAction::Diff => {
                println!("{}", core::diff_configs(&repo));
                Ok(())
            }
        },
        Some(Command::Tools { action }) => match action.unwrap_or(ToolsAction::List) {
            ToolsAction::List => {
                println!("{}", core::list_tools(&repo));
                Ok(())
            }
            ToolsAction::Add { tool, version } => {
                let mut cmd_args = vec!["run", "tools:add", &tool];
                if let Some(ref v) = version {
                    cmd_args.push(v);
                }
                core::run_interactive("mise", &cmd_args, Some(&repo))
            }
            ToolsAction::Outdated => core::run_interactive("mise", &["outdated"], Some(&repo)),
        },
        Some(Command::Secrets { action }) => match action {
            SecretsAction::Scan => {
                println!("{}", core::scan_secrets(&repo));
                Ok(())
            }
            SecretsAction::Keygen => {
                core::run_interactive("mise", &["run", "secrets:age-keygen"], Some(&repo))
            }
            SecretsAction::Track { path } => core::run_interactive(
                "mise",
                &["run", "dotfiles:track-secret", &path],
                Some(&repo),
            ),
            SecretsAction::Sync => core::run_interactive("gopass", &["sync"], Some(&repo)),
        },
        Some(Command::Setup { args }) => {
            let mut full: Vec<&str> = vec!["run", "setup"];
            for a in &args {
                full.push(a);
            }
            core::run_interactive("mise", &full, Some(&repo))
        }
    };

    if let Err(e) = result {
        eprintln!("error: {e}");
        ExitCode::FAILURE
    } else {
        ExitCode::SUCCESS
    }
}

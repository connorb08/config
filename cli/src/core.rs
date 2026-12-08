use std::env;
use std::fs;
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum PostEditHook {
    None,
    Palette,
    ShellAliases,
}

#[derive(Debug, Clone, Copy)]
pub struct ConfigTarget {
    pub name: &'static str,
    pub rel_path: &'static str,
    pub description: &'static str,
    pub post_edit: PostEditHook,
}

pub const CONFIG_TARGETS: &[ConfigTarget] = &[
    ConfigTarget {
        name: "mise",
        rel_path: "mise.toml",
        description: "Main mise config, settings, and tasks",
        post_edit: PostEditHook::None,
    },
    ConfigTarget {
        name: "tools",
        rel_path: "tools.toml",
        description: "Pinned CLI tools and versions",
        post_edit: PostEditHook::None,
    },
    ConfigTarget {
        name: "sync",
        rel_path: "mise.sync.toml",
        description: "2-way autosync background services",
        post_edit: PostEditHook::None,
    },
    ConfigTarget {
        name: "local",
        rel_path: "mise.local.toml",
        description: "Machine-local mise variables (gitignored)",
        post_edit: PostEditHook::None,
    },
    ConfigTarget {
        name: "aliases",
        rel_path: "dotfiles/shells/shared/aliases.toml",
        description: "Shared shell aliases (auto-regenerates sh/fish/nu)",
        post_edit: PostEditHook::ShellAliases,
    },
    ConfigTarget {
        name: "palette",
        rel_path: "palette.toml",
        description: "Global colour palette (auto-regenerates themes)",
        post_edit: PostEditHook::Palette,
    },
    ConfigTarget {
        name: "env",
        rel_path: "templates/dotfiles/shells/shared/environment.sh.tmpl",
        description: "POSIX (bash/zsh) environment template",
        post_edit: PostEditHook::Palette,
    },
    ConfigTarget {
        name: "fish-env",
        rel_path: "templates/dotfiles/shells/fish/config.d/environment.fish.tmpl",
        description: "Fish environment template",
        post_edit: PostEditHook::Palette,
    },
    ConfigTarget {
        name: "nu-env",
        rel_path: "templates/dotfiles/shells/nushell/config.d/environment.nu.tmpl",
        description: "Nushell environment template",
        post_edit: PostEditHook::Palette,
    },
    ConfigTarget {
        name: "git",
        rel_path: "dotfiles/vc/gitconfig",
        description: "Git configuration",
        post_edit: PostEditHook::None,
    },
    ConfigTarget {
        name: "nvim",
        rel_path: "dotfiles/neovim/nvim/init.lua",
        description: "Neovim entrypoint",
        post_edit: PostEditHook::None,
    },
    ConfigTarget {
        name: "tmux",
        rel_path: "templates/dotfiles/tmux/tmux.conf.tmpl",
        description: "tmux configuration template",
        post_edit: PostEditHook::Palette,
    },
    ConfigTarget {
        name: "wezterm",
        rel_path: "dotfiles/wezterm/wezterm.lua",
        description: "WezTerm configuration",
        post_edit: PostEditHook::None,
    },
    ConfigTarget {
        name: "starship",
        rel_path: "templates/dotfiles/starship/starship.toml.tmpl",
        description: "Starship prompt template",
        post_edit: PostEditHook::Palette,
    },
    ConfigTarget {
        name: "setup",
        rel_path: "setup.sh",
        description: "One-liner workstation bootstrap script",
        post_edit: PostEditHook::None,
    },
    ConfigTarget {
        name: "gitleaks",
        rel_path: ".gitleaks.toml",
        description: "Gitleaks secret scanner rules & allowlist",
        post_edit: PostEditHook::None,
    },
];

pub fn find_config_target(name: &str) -> Option<&'static ConfigTarget> {
    let needle = name.trim().to_ascii_lowercase();
    CONFIG_TARGETS.iter().find(|t| t.name == needle)
}

pub fn home_dir() -> Option<PathBuf> {
    env::var_os("HOME")
        .or_else(|| env::var_os("USERPROFILE"))
        .map(PathBuf::from)
}

fn looks_like_repo(path: &Path) -> bool {
    path.join("mise.toml").is_file() && path.join("tools.toml").is_file()
}

pub fn find_repo_root() -> Result<PathBuf, String> {
    for var in ["DOTFILES_DIR", "CONFIG_SYNC_DIR"] {
        if let Ok(explicit) = env::var(var) {
            let p = PathBuf::from(&explicit);
            if looks_like_repo(&p) {
                return Ok(p);
            }
        }
    }

    if let Ok(cwd) = env::current_dir() {
        for ancestor in cwd.ancestors() {
            if looks_like_repo(ancestor) {
                return Ok(ancestor.to_path_buf());
            }
        }
    }

    if let Ok(exe) = env::current_exe() {
        let resolved = fs::canonicalize(&exe).unwrap_or(exe);
        for ancestor in resolved.ancestors() {
            if looks_like_repo(ancestor) {
                return Ok(ancestor.to_path_buf());
            }
        }
    }

    if let Some(home) = home_dir() {
        for rel in [
            ".dotfiles",
            ".local/share/dotfiles",
            "dotfiles",
            "config-sync",
        ] {
            let candidate = home.join(rel);
            if looks_like_repo(&candidate) {
                return Ok(candidate);
            }
        }
    }

    let symlink_root = PathBuf::from("/config");
    if looks_like_repo(&symlink_root) {
        return Ok(symlink_root);
    }

    Err("Could not locate dotfiles repository (expected ~/.dotfiles or set DOTFILES_DIR).".into())
}

/// Strip ANSI/VT escape sequences (CSI, OSC, and 2-byte ESC codes) and CRs so
/// captured subprocess output renders cleanly in the TUI and plain CLI.
pub fn strip_ansi(input: &str) -> String {
    let mut out = String::with_capacity(input.len());
    let mut chars = input.chars().peekable();
    while let Some(c) = chars.next() {
        if c == '\x1b' {
            match chars.peek().copied() {
                // CSI: ESC [ <param/intermediate bytes 0x20..=0x3F>* <final byte 0x40..=0x7E>
                Some('[') => {
                    chars.next();
                    while let Some(next) = chars.next() {
                        if ('@'..='~').contains(&next) {
                            break;
                        }
                    }
                }
                // OSC: ESC ] ... (BEL | ESC \)
                Some(']') => {
                    chars.next();
                    while let Some(next) = chars.next() {
                        if next == '\x07' {
                            break;
                        }
                        if next == '\x1b' && chars.peek() == Some(&'\\') {
                            chars.next();
                            break;
                        }
                    }
                }
                // Other 2-byte escape sequence (e.g. ESC ( B, ESC c)
                Some(_) => {
                    chars.next();
                }
                None => {}
            }
        } else if c != '\r' {
            out.push(c);
        }
    }
    out
}

pub fn run_capture(program: &str, args: &[&str], cwd: Option<&Path>) -> (bool, String) {
    let mut cmd = Command::new(program);
    cmd.args(args)
        .env("NO_COLOR", "1")
        .env("CLICOLOR", "0");
    if let Some(dir) = cwd {
        cmd.current_dir(dir);
    }
    match cmd.output() {
        Ok(out) => {
            let mut combined = String::new();
            let stdout = strip_ansi(&String::from_utf8_lossy(&out.stdout));
            let stderr = strip_ansi(&String::from_utf8_lossy(&out.stderr));
            if !stdout.trim().is_empty() {
                combined.push_str(stdout.trim_end());
            }
            if !stderr.trim().is_empty() {
                if !combined.is_empty() {
                    combined.push('\n');
                }
                combined.push_str(stderr.trim_end());
            }
            (out.status.success(), combined)
        }
        Err(e) => (false, format!("failed to run `{program}`: {e}")),
    }
}

pub fn run_interactive(program: &str, args: &[&str], cwd: Option<&Path>) -> Result<(), String> {
    let mut cmd = Command::new(program);
    cmd.args(args)
        .stdin(Stdio::inherit())
        .stdout(Stdio::inherit())
        .stderr(Stdio::inherit());
    if let Some(dir) = cwd {
        cmd.current_dir(dir);
    }
    let status = cmd
        .status()
        .map_err(|e| format!("failed to launch `{program}`: {e}"))?;
    if status.success() {
        Ok(())
    } else {
        Err(format!("`{program}` exited with status {status}"))
    }
}

fn age_key_candidates(home: &Path) -> Vec<PathBuf> {
    let mut paths = Vec::new();
    for var in ["MISE_AGE_KEY_FILE", "SOPS_AGE_KEY_FILE", "AGE_KEY_FILE"] {
        if let Ok(val) = env::var(var) {
            if !val.trim().is_empty() {
                paths.push(PathBuf::from(val));
            }
        }
    }
    paths.push(home.join(".config").join("mise").join("age.txt"));
    paths.push(home.join(".config").join("gopass").join("age").join("identities"));
    #[cfg(windows)]
    if let Ok(appdata) = env::var("APPDATA") {
        paths.push(PathBuf::from(appdata).join("gopass").join("age").join("identities"));
    }
    paths.push(home.join(".config").join("sops").join("age").join("keys.txt"));
    paths.push(home.join(".config").join("age").join("key.txt"));
    paths
}

fn expand_tilde(path: &str, home: &Path) -> PathBuf {
    if let Some(rest) = path.strip_prefix("~/") {
        home.join(rest)
    } else if path == "~" {
        home.to_path_buf()
    } else {
        PathBuf::from(path)
    }
}

pub fn run_doctor(repo: &Path) -> String {
    let mut lines: Vec<String> = vec![
        format!("=== cb doctor ({}) ===", repo.display()),
        String::new(),
    ];
    let mut ok = 0usize;
    let mut warn = 0usize;
    let mut fail = 0usize;

    let mut check = |level: &str, msg: String| {
        match level {
            "OK" => ok += 1,
            "WARN" => warn += 1,
            _ => fail += 1,
        }
        lines.push(format!("[{level:<4}] {msg}"));
    };

    // 1. Repository & git status
    let (git_ok, branch) = run_capture("git", &["rev-parse", "--abbrev-ref", "HEAD"], Some(repo));
    if git_ok {
        let (_, status_out) = run_capture("git", &["status", "--short"], Some(repo));
        let dirty = status_out.lines().count();
        if dirty == 0 {
            check("OK", format!("Git repo on branch '{branch}' (clean)"));
        } else {
            check(
                "WARN",
                format!("Git repo on branch '{branch}' ({dirty} uncommitted change(s))"),
            );
        }
    } else {
        check("FAIL", format!("Git repo check failed: {branch}"));
    }

    // 2. Core tools
    let tools = [
        ("mise", &["--version"][..]),
        ("nu", &["--version"][..]),
        ("age", &["--version"][..]),
        ("gopass", &["--version"][..]),
        ("fnox", &["--version"][..]),
        ("gitleaks", &["version"][..]),
        ("pre-commit", &["--version"][..]),
        ("git", &["--version"][..]),
    ];
    for (bin, args) in tools {
        let (found, out) = run_capture(bin, args, None);
        if found {
            let first_line = out.lines().next().unwrap_or("installed").trim();
            check("OK", format!("{bin:<11} {first_line}"));
        } else {
            check("FAIL", format!("{bin:<11} not found on PATH"));
        }
    }

    // 3. Age identity, gopass password store & mise global configs
    if let Some(home) = home_dir() {
        let found_keys: Vec<PathBuf> = age_key_candidates(&home)
            .into_iter()
            .filter(|p| p.is_file())
            .collect();

        if !found_keys.is_empty() {
            for age_key in found_keys {
                #[cfg(unix)]
                {
                    use std::os::unix::fs::PermissionsExt;
                    if let Ok(meta) = fs::metadata(&age_key) {
                        let mode = meta.permissions().mode() & 0o777;
                        if mode & 0o077 == 0 {
                            check("OK", format!("age key present ({}, {:04o})", age_key.display(), mode));
                        } else {
                            check(
                                "WARN",
                                format!(
                                    "age key permissions are {:o}, expected 600 ({})",
                                    mode,
                                    age_key.display()
                                ),
                            );
                        }
                    }
                }
                #[cfg(not(unix))]
                {
                    check("OK", format!("age key present ({})", age_key.display()));
                }
            }
        } else {
            let (gp_ok, gp_ids) = run_capture("gopass", &["age", "identities"], None);
            let recipient = gp_ids
                .split_whitespace()
                .find(|tok| tok.starts_with("age1"));
            if gp_ok && recipient.is_some() {
                check(
                    "OK",
                    format!("age identity configured in gopass ({})", recipient.unwrap()),
                );
            } else {
                check(
                    "WARN",
                    format!(
                        "age key missing (checked ~/.config/mise/age.txt and ~/.config/gopass/age/identities); run `cb secrets keygen`"
                    ),
                );
            }
        }

        let (store_ok, store_out) = run_capture("gopass", &["config", "mounts.path"], None);
        let store_raw = store_out.trim();
        if store_ok && !store_raw.is_empty() {
            let store_path = expand_tilde(store_raw, &home);
            if store_path.join(".git").exists() {
                check("OK", format!("gopass store mounted ({})", store_path.display()));
            } else {
                check(
                    "WARN",
                    format!(
                        "gopass store not cloned yet ({}); run `mise run gopass:join`",
                        store_path.display()
                    ),
                );
            }
        }

        let mise_cfg = home.join(".config").join("mise").join("config.toml");
        if mise_cfg.is_file() {
            check("OK", "Global ~/.config/mise/config.toml present".into());
        } else {
            check("WARN", "Global ~/.config/mise/config.toml missing".into());
        }

        let mise_local = home.join(".config").join("mise").join("config.local.toml");
        if mise_local.is_file() {
            check("OK", "Machine-local ~/.config/mise/config.local.toml present".into());
        } else {
            check(
                "WARN",
                "~/.config/mise/config.local.toml missing (run `mise run setup --only secrets,sync`)".into(),
            );
        }
    }

    // 4. Pre-commit hook
    let hook = repo.join(".git").join("hooks").join("pre-commit");
    if hook.is_file() {
        check("OK", "pre-commit hook installed (.git/hooks/pre-commit)".into());
    } else {
        check(
            "WARN",
            "pre-commit hook not installed (run `mise run setup:hooks`)".into(),
        );
    }

    // 5. Shell aliases drift check
    let (alias_ok, alias_out) = run_capture(
        "nu",
        &[
            "--no-config-file",
            "scripts/shell-aliases.nu",
            "dotfiles/shells/shared",
            "--check",
        ],
        Some(repo),
    );
    if alias_ok {
        check("OK", "Shared shell aliases up to date".into());
    } else {
        check("WARN", format!("Shared shell aliases drift: {alias_out}"));
    }

    // 6. Sync services status
    let (svc_ok, svc_out) = run_capture(
        "mise",
        &["-E", "sync", "bootstrap", "services", "status"],
        Some(repo),
    );
    if svc_ok {
        let running = svc_out
            .lines()
            .filter(|l| l.contains("user-service:"))
            .collect::<Vec<_>>();
        for line in running {
            let level = if line.contains("running") && line.contains("unchanged") {
                "OK"
            } else {
                "WARN"
            };
            check(level, format!("Service: {}", line.trim()));
        }
    } else {
        check("WARN", "Could not query mise sync services".into());
    }

    lines.push(String::new());
    lines.push(format!("Summary: {ok} ok, {warn} warnings, {fail} failures"));
    lines.join("\n")
}

pub fn run_status(repo: &Path) -> String {
    let mut out = Vec::new();
    out.push(format!("=== Status ({}) ===", repo.display()));

    let (_, git_status) = run_capture("git", &["status", "--short", "--branch"], Some(repo));
    out.push("\n-- Git --".into());
    out.push(if git_status.is_empty() {
        "(clean)".into()
    } else {
        git_status
    });

    let (_, svc) = run_capture(
        "mise",
        &["-E", "sync", "bootstrap", "services", "status"],
        Some(repo),
    );
    out.push("\n-- Sync Services --".into());
    out.push(if svc.is_empty() {
        "(unavailable)".into()
    } else {
        svc
    });

    let (_, dot_status) = run_capture("mise", &["dot", "status"], Some(repo));
    out.push("\n-- Mise Dotfiles --".into());
    out.push(if dot_status.is_empty() {
        "(no output)".into()
    } else {
        dot_status
    });

    out.join("\n")
}

pub fn run_sync(repo: &Path) -> String {
    let mut out = Vec::new();
    let (ok1, s1) = run_capture("mise", &["run", "dotfiles:sync"], Some(repo));
    out.push(format!(
        "[{}] dotfiles:sync\n{}",
        if ok1 { "OK" } else { "FAIL" },
        s1
    ));

    let (ok2, s2) = run_capture("mise", &["dot", "sync", "--best-effort"], Some(repo));
    out.push(format!(
        "\n[{}] mise dot sync\n{}",
        if ok2 { "OK" } else { "WARN" },
        if s2.is_empty() { "(no changes)" } else { &s2 }
    ));
    out.join("\n")
}

pub fn list_configs(repo: &Path) -> String {
    let mut lines = vec![format!("Managed config files in {}:", repo.display()), String::new()];
    for t in CONFIG_TARGETS {
        let exists = if repo.join(t.rel_path).exists() {
            " "
        } else {
            "*"
        };
        lines.push(format!(
            "  {exists} {:<10} {:<56} {}",
            t.name, t.rel_path, t.description
        ));
    }
    lines.push(String::new());
    lines.push("Edit any file with: cb config edit <name>   (* = not created yet)".into());
    lines.join("\n")
}

pub fn edit_config(repo: &Path, name: &str) -> Result<String, String> {
    let target = find_config_target(name).ok_or_else(|| {
        let names = CONFIG_TARGETS
            .iter()
            .map(|t| t.name)
            .collect::<Vec<_>>()
            .join(", ");
        format!("Unknown config '{name}'. Available: {names}")
    })?;

    let path = repo.join(target.rel_path);
    let editor = env::var("VISUAL")
        .or_else(|_| env::var("EDITOR"))
        .unwrap_or_else(|_| "nvim".into());
    let path_str = path.to_string_lossy().to_string();

    run_interactive(&editor, &[&path_str], Some(repo))?;

    let mut msg = format!("[OK] Edited {} ({})", target.name, target.rel_path);
    match target.post_edit {
        PostEditHook::Palette => {
            let (ok, out) = run_capture("mise", &["run", "palette"], Some(repo));
            msg.push_str(&format!(
                "\n[{}] Regenerated palette templates: {}",
                if ok { "OK" } else { "FAIL" },
                out
            ));
        }
        PostEditHook::ShellAliases => {
            let (ok, out) = run_capture("mise", &["run", "setup:shell-aliases"], Some(repo));
            msg.push_str(&format!(
                "\n[{}] Regenerated shell aliases: {}",
                if ok { "OK" } else { "FAIL" },
                out
            ));
        }
        PostEditHook::None => {}
    }

    Ok(msg)
}

pub fn apply_configs(repo: &Path) -> String {
    let mut out = Vec::new();
    for (label, args) in [
        ("palette", &["run", "palette"][..]),
        ("setup:shell-aliases", &["run", "setup:shell-aliases"][..]),
        ("mise dot apply", &["dot", "apply", "--yes"][..]),
    ] {
        let (ok, res) = run_capture("mise", args, Some(repo));
        out.push(format!(
            "[{}] {label}{}",
            if ok { "OK" } else { "FAIL" },
            if res.is_empty() {
                String::new()
            } else {
                format!("\n{res}")
            }
        ));
    }
    out.join("\n")
}

pub fn diff_configs(repo: &Path) -> String {
    let mut out = Vec::new();
    let (_, git_diff) = run_capture("git", &["status", "--short"], Some(repo));
    out.push("-- Git status --".into());
    out.push(if git_diff.is_empty() {
        "(clean)".into()
    } else {
        git_diff
    });

    let (_, dot_diff) = run_capture("mise", &["dot", "diff"], Some(repo));
    out.push("\n-- mise dot diff --".into());
    out.push(if dot_diff.is_empty() {
        "(no pending dotfile changes)".into()
    } else {
        dot_diff
    });

    out.join("\n")
}

pub fn list_tools(repo: &Path) -> String {
    let path = repo.join("tools.toml");
    match fs::read_to_string(&path) {
        Ok(content) => {
            let mut lines = vec![format!("=== Pinned Tools ({}) ===", path.display())];
            let mut in_tools = false;
            for line in content.lines() {
                let trimmed = line.trim();
                if trimmed == "[tools]" {
                    in_tools = true;
                    continue;
                }
                if trimmed.starts_with('[') {
                    in_tools = false;
                }
                if in_tools && !trimmed.is_empty() && !trimmed.starts_with('#') {
                    lines.push(format!("  {trimmed}"));
                }
            }
            lines.join("\n")
        }
        Err(e) => format!("[FAIL] Could not read {}: {e}", path.display()),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn finds_known_config_targets_case_insensitively() {
        let aliases = find_config_target("ALIASES").expect("aliases target");
        assert_eq!(aliases.rel_path, "dotfiles/shells/shared/aliases.toml");
        assert_eq!(aliases.post_edit, PostEditHook::ShellAliases);

        let palette = find_config_target("palette").expect("palette target");
        assert_eq!(palette.post_edit, PostEditHook::Palette);
        assert!(find_config_target("nonexistent").is_none());
    }

    #[test]
    fn all_config_target_names_are_unique() {
        let mut names: Vec<&str> = CONFIG_TARGETS.iter().map(|t| t.name).collect();
        let original_len = names.len();
        names.sort_unstable();
        names.dedup();
        assert_eq!(names.len(), original_len);
    }

    #[test]
    fn strip_ansi_removes_csi_osc_and_cr_while_keeping_unicode() {
        let gitleaks = "\x1b[90m12:53AM\x1b[0m \x1b[32mINF\x1b[0m \x1b[1m84 commits scanned.\x1b[0m\r\n";
        assert_eq!(strip_ansi(gitleaks), "12:53AM INF 84 commits scanned.\n");

        let osc = "\x1b]8;;https://example.com\x07link\x1b]8;;\x07 ○ │╲ ░";
        assert_eq!(strip_ansi(osc), "link ○ │╲ ░");

        let rgb = "\x1b[38;2;255;90;103mred\x1b[0m";
        assert_eq!(strip_ansi(rgb), "red");
    }
}

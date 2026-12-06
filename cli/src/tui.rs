use crate::core::{self, CONFIG_TARGETS};
use crossterm::event::{self, Event, KeyCode, KeyEventKind};
use crossterm::terminal::{EnterAlternateScreen, LeaveAlternateScreen, disable_raw_mode, enable_raw_mode};
use crossterm::execute;
use ratatui::{
    DefaultTerminal,
    layout::{Constraint, Layout},
    style::{Color, Modifier, Style},
    text::{Line, Span},
    widgets::{Block, List, ListItem, ListState, Paragraph, Wrap},
};
use std::io;
use std::path::Path;

#[derive(Clone, Copy, PartialEq, Eq)]
enum ViewMode {
    Actions,
    Configs,
}

#[derive(Clone, Copy)]
struct MenuAction {
    label: &'static str,
    description: &'static str,
    kind: ActionKind,
}

#[derive(Clone, Copy)]
enum ActionKind {
    Doctor,
    Status,
    Sync,
    ConfigApply,
    ConfigDiff,
    SecretsScan,
    ToolsList,
    ToolsOutdated,
    OpenConfigs,
}

const MENU_ACTIONS: &[MenuAction] = &[
    MenuAction {
        label: "doctor",
        description: "Run workstation health check",
        kind: ActionKind::Doctor,
    },
    MenuAction {
        label: "status",
        description: "Git, services & mise dot status",
        kind: ActionKind::Status,
    },
    MenuAction {
        label: "sync",
        description: "Run 2-way dotfiles sync now",
        kind: ActionKind::Sync,
    },
    MenuAction {
        label: "config edit",
        description: "Browse & edit config files",
        kind: ActionKind::OpenConfigs,
    },
    MenuAction {
        label: "config apply",
        description: "Regenerate & apply dotfiles",
        kind: ActionKind::ConfigApply,
    },
    MenuAction {
        label: "config diff",
        description: "Show pending config diffs",
        kind: ActionKind::ConfigDiff,
    },
    MenuAction {
        label: "secrets scan",
        description: "Scan repo with gitleaks",
        kind: ActionKind::SecretsScan,
    },
    MenuAction {
        label: "tools list",
        description: "List pinned tools in tools.toml",
        kind: ActionKind::ToolsList,
    },
    MenuAction {
        label: "tools outdated",
        description: "Check for outdated tools",
        kind: ActionKind::ToolsOutdated,
    },
];

pub fn run(repo: &Path) -> io::Result<()> {
    ratatui::run(|terminal| app_loop(terminal, repo))
}

fn colorize_line(line: &str) -> Line<'_> {
    if line.starts_with("[OK") {
        Line::from(Span::styled(line, Style::default().fg(Color::Green)))
    } else if line.starts_with("[WARN") {
        Line::from(Span::styled(line, Style::default().fg(Color::Yellow)))
    } else if line.starts_with("[FAIL") {
        Line::from(Span::styled(line, Style::default().fg(Color::Red)))
    } else if line.starts_with("===") || line.starts_with("--") {
        Line::from(Span::styled(
            line,
            Style::default()
                .fg(Color::Cyan)
                .add_modifier(Modifier::BOLD),
        ))
    } else {
        Line::from(line)
    }
}

fn app_loop(terminal: &mut DefaultTerminal, repo: &Path) -> io::Result<()> {
    let mut mode = ViewMode::Actions;
    let mut action_state = ListState::default();
    action_state.select(Some(0));
    let mut config_state = ListState::default();
    config_state.select(Some(0));

    let mut output = format!(
        "=== cb ({}) ===\n\nSelect an action and press Enter, or press 'c' to browse & edit configs.",
        repo.display()
    );
    let mut scroll: u16 = 0;

    loop {
        terminal.draw(|frame| {
            let [main_area, footer_area] =
                Layout::vertical([Constraint::Min(3), Constraint::Length(1)]).areas(frame.area());
            let [left, right] =
                Layout::horizontal([Constraint::Percentage(34), Constraint::Percentage(66)])
                    .areas(main_area);

            let highlight = Style::default()
                .fg(Color::Black)
                .bg(Color::Cyan)
                .add_modifier(Modifier::BOLD);

            match mode {
                ViewMode::Actions => {
                    let items: Vec<ListItem> = MENU_ACTIONS
                        .iter()
                        .map(|a| {
                            ListItem::new(Line::from(vec![
                                Span::styled(
                                    format!("{:<15}", a.label),
                                    Style::default().add_modifier(Modifier::BOLD),
                                ),
                                Span::raw(a.description),
                            ]))
                        })
                        .collect();
                    let list = List::new(items)
                        .block(Block::bordered().title(" cb — Actions "))
                        .highlight_style(highlight)
                        .highlight_symbol("> ");
                    frame.render_stateful_widget(list, left, &mut action_state);
                }
                ViewMode::Configs => {
                    let items: Vec<ListItem> = CONFIG_TARGETS
                        .iter()
                        .map(|t| {
                            ListItem::new(Line::from(vec![
                                Span::styled(
                                    format!("{:<10}", t.name),
                                    Style::default().add_modifier(Modifier::BOLD),
                                ),
                                Span::raw(t.description),
                            ]))
                        })
                        .collect();
                    let list = List::new(items)
                        .block(Block::bordered().title(" cb — Config Files (Esc: Back) "))
                        .highlight_style(highlight)
                        .highlight_symbol("> ");
                    frame.render_stateful_widget(list, left, &mut config_state);
                }
            }

            let styled_lines: Vec<Line> = output.lines().map(colorize_line).collect();
            let output_box = Paragraph::new(styled_lines)
                .block(Block::bordered().title(" Output (PgUp/PgDn or [/] to scroll) "))
                .wrap(Wrap { trim: false })
                .scroll((scroll, 0));
            frame.render_widget(output_box, right);

            let help = match mode {
                ViewMode::Actions => {
                    " ↑/↓ or j/k: Move  •  Enter: Run  •  c: Configs  •  [/]: Scroll  •  q: Quit "
                }
                ViewMode::Configs => {
                    " ↑/↓ or j/k: Move  •  Enter: Edit in $EDITOR  •  Esc/b: Back  •  q: Quit "
                }
            };
            let footer = Paragraph::new(help)
                .style(Style::default().fg(Color::DarkGray));
            frame.render_widget(footer, footer_area);
        })?;

        if let Event::Key(key) = event::read()? {
            if key.kind != KeyEventKind::Press {
                continue;
            }
            match key.code {
                KeyCode::Char('q') => break Ok(()),
                KeyCode::Esc => {
                    if mode == ViewMode::Configs {
                        mode = ViewMode::Actions;
                    } else {
                        break Ok(());
                    }
                }
                KeyCode::Char('b') if mode == ViewMode::Configs => {
                    mode = ViewMode::Actions;
                }
                KeyCode::Char('c') if mode == ViewMode::Actions => {
                    mode = ViewMode::Configs;
                }
                KeyCode::Down | KeyCode::Char('j') => match mode {
                    ViewMode::Actions => action_state.select_next(),
                    ViewMode::Configs => config_state.select_next(),
                },
                KeyCode::Up | KeyCode::Char('k') => match mode {
                    ViewMode::Actions => action_state.select_previous(),
                    ViewMode::Configs => config_state.select_previous(),
                },
                KeyCode::PageDown | KeyCode::Char(']') => {
                    scroll = scroll.saturating_add(5);
                }
                KeyCode::PageUp | KeyCode::Char('[') => {
                    scroll = scroll.saturating_sub(5);
                }
                KeyCode::Enter => {
                    scroll = 0;
                    match mode {
                        ViewMode::Actions => {
                            if let Some(i) = action_state.selected() {
                                if let Some(action) = MENU_ACTIONS.get(i) {
                                    match action.kind {
                                        ActionKind::Doctor => output = core::run_doctor(repo),
                                        ActionKind::Status => output = core::run_status(repo),
                                        ActionKind::Sync => output = core::run_sync(repo),
                                        ActionKind::ConfigApply => {
                                            output = core::apply_configs(repo)
                                        }
                                        ActionKind::ConfigDiff => output = core::diff_configs(repo),
                                        ActionKind::SecretsScan => {
                                            output = core::scan_secrets(repo)
                                        }
                                        ActionKind::ToolsList => output = core::list_tools(repo),
                                        ActionKind::ToolsOutdated => {
                                            let (ok, res) =
                                                core::run_capture("mise", &["outdated"], Some(repo));
                                            output = format!(
                                                "[{}] mise outdated\n{}",
                                                if ok { "OK" } else { "WARN" },
                                                if res.is_empty() {
                                                    "All tools are up to date."
                                                } else {
                                                    &res
                                                }
                                            );
                                        }
                                        ActionKind::OpenConfigs => {
                                            mode = ViewMode::Configs;
                                            output = core::list_configs(repo);
                                        }
                                    }
                                }
                            }
                        }
                        ViewMode::Configs => {
                            if let Some(i) = config_state.selected() {
                                if let Some(target) = CONFIG_TARGETS.get(i) {
                                    // Suspend TUI while $EDITOR runs, then resume cleanly.
                                    disable_raw_mode()?;
                                    execute!(io::stdout(), LeaveAlternateScreen)?;
                                    let res = core::edit_config(repo, target.name);
                                    execute!(io::stdout(), EnterAlternateScreen)?;
                                    enable_raw_mode()?;
                                    terminal.clear()?;
                                    output = match res {
                                        Ok(msg) => msg,
                                        Err(e) => format!("[FAIL] {e}"),
                                    };
                                }
                            }
                        }
                    }
                }
                _ => {}
            }
        }
    }
}

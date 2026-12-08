# linux-setup

This repository contains the scripts and configuration I use to reproduce my Linux workstation. I use it on CachyOS with Hyprland and Quickshell. It is a personal setup, not a general-purpose Arch installer; the individual scripts can also be used as references or run on their own where their prerequisites are met.

The setup covers:

- A Wayland desktop designed for comfortable use with both keyboard and mouse, with project sessions, workspaces, scratchpads, and contextual launchers. The session core is a separate project: [Session Manager](https://github.com/ForgeDuSavoir/session-manager).
- Applications and configuration for development, creative work, and everyday use, plus webapps with separate Firefox profiles.
- Local utilities for system updates, dictation, transcription, and media workflows.

## Philosophy

I build this setup around the work I actually do. I prefer tools with a clear purpose that work well together and can be replaced independently. I keep configuration explicit and versioned so I can understand, change, and reproduce the setup. Simplicity is a guide, not a rule: an extra dependency is worth it if it makes everyday work easier.

I use text and open formats wherever they make work easier to search, edit, automate, or carry between tools. I prefer graphical tools where they fit the task better, such as video editing and design. The format should serve the work, not the other way around.

I keep work contexts separate so I can switch tasks without losing my place. Sessions group what I need to resume a task, while workspaces arrange the windows I need together. Launchers and notifications should help me find what matters in the current context without pulling my attention elsewhere unnecessarily.

I automate repetitive steps when doing so saves effort, but I want to understand what the system does and stay in charge of consequential decisions. The same principle applies to AI: it can help with the work without taking control of the workflow.

I design this setup around comfort, not around using the keyboard or mouse exclusively. When my right hand is on the mouse, I prefer shortcuts I can reach with my left hand alone so I don't have to keep moving between the mouse and keyboard. When I'm typing with both hands, I favor shortcuts that fit that posture instead. The aim is to make each action comfortable from where my hands already are.

## Getting started

Read the [installation guide](docs/installation.md) before running any installer. The full setup changes both user settings and system configuration; use a targeted script if you only want one component.

| Directory | Contents |
| --- | --- |
| [`packages/`](packages/) | Application and tool installers |
| [`configs/`](configs/) | Desktop, application, and service configuration |
| [`docs/`](docs/) | User guides: [system updates](docs/safe-update.md) and [snapshot restoration](docs/restore-snapshot.md) |
| [`scripts/`](scripts/) | [Text tools](scripts/text-tools/README.md) and other utilities |
| [`webapps/`](webapps/) | Firefox profiles and desktop entries for webapps |
| [`runtime/`](runtime/) | [Desktop and media helper source, tests, and technical documentation](runtime/README.md) |

See also [workspace navigation](configs/hypr/workspace-navigation.md), [application defaults](configs/default_applications/README.md), and [OBS integration](configs/obs/README.md).

## License

[MIT](LICENSE)

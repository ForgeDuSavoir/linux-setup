# linux-setup

This repository contains the scripts and configuration I use to reproduce my Linux workstation. I use it on CachyOS with Hyprland and Quickshell. It is a personal setup, not a general-purpose Arch installer; the individual scripts can also be used as references or run on their own where their prerequisites are met.

The setup covers:

- A Wayland desktop designed for comfortable use with both keyboard and mouse, with project sessions, workspaces, scratchpads, and contextual launchers. The session core is a separate project: [Session Manager](https://github.com/ForgeDuSavoir/session-manager).
- Applications and configuration for development, creative work, and everyday use, plus webapps with separate Firefox profiles.
- Local utilities for system updates, dictation, transcription, and media workflows.

## Getting started

Read the [installation guide](docs/installation.md) before running any installer. The full setup changes both user settings and system configuration; use a targeted script if you only want one component.

| Directory | Contents |
| --- | --- |
| [`packages/`](packages/) | Application and tool installers |
| [`configs/`](configs/) | Desktop, application, and service configuration |
| [`scripts/`](scripts/) | [System updates](scripts/safe-update/README.md), [text tools](scripts/text-tools/README.md), and other utilities |
| [`webapps/`](webapps/) | Firefox profiles and desktop entries for webapps |
| [`runtime/`](runtime/) | [Desktop and media helper source, tests, and technical documentation](runtime/README.md) |

See also [workspace navigation](configs/hypr/workspace-navigation.md), [application defaults](configs/default_applications/README.md), and [OBS integration](configs/obs/README.md).

## License

[MIT](LICENSE)

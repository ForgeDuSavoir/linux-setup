# Installation

This is a personal workstation setup for CachyOS. Review the scripts before running them on an existing machine. The full setup is not an unattended bootstrap for a generic Arch installation.

## Start with one component

Clone the repository and inspect the installer for the component you want. For example, to install the `safe-update` wrapper without running an update:

```sh
git clone https://github.com/ForgeDuSavoir/linux-setup.git
cd linux-setup
bash scripts/safe-update/install_safe-update.sh
```

Installing a wrapper does not install all its dependencies. See the [safe-update guide](safe-update.md) before using it and the [snapshot restoration guide](restore-snapshot.md) for recovery. For desktop setup, start with the [Hyprland installer](../configs/hypr/install_hyprland_config.sh) and the [desktop deployment documentation](../runtime/R8-deployment.md). Keep compatible Hyprland, Quickshell, and session helpers together when updating that integration.

## Before a full setup

- Use an up-to-date CachyOS system and run as your regular user with access to `sudo`. The Snapper configuration expects a Btrfs root filesystem. Review and back up existing user settings and system configuration first.
- **Hyprland 0.57.2** is the desktop reference version on this CachyOS workstation (`hyprctl version`). It is not a package pin or a minimum supported version. Compatibility with other releases is not guaranteed; see [workspace navigation](../configs/hypr/workspace-navigation.md) for the 0.57 scratchpad behavior.
- The [Session Manager installer](../packages/productivity/session-manager/install_session_manager.sh) requires the Rust toolchain `1.96.1` installed through `rustup`. It refuses to replace the binary while the known user service is running. State migration, when needed, is a separate operation; see the [protocol transition guide](../configs/session-manager/neutral-v3-transition.md).
- Prepare `configs/hosts/hosts.private` from the [hosts template](../configs/hosts/hosts.private.example), and `configs/zerotier/.env` from the [ZeroTier template](../configs/zerotier/.env.example). The configuration phase requires both files. It updates `/etc/hosts` and enables ZeroTier and joins the configured network. Do not include real local values in Git.
- The Git setup uses an Ed25519 SSH key and GitHub SSH access. You can provide identity values in `configs/git/.env` using the [Git template](../configs/git/.env.example), or answer the prompts. Review the Git script before running it against an existing setup.
- The [ArtCraft installer](../packages/artcraft/install_artcraft_apps.sh) expects an already populated release archive with x86-64 Arch packages and checksums. Use `ARTCRAFT_RELEASES_DIR` to point to it; otherwise the script uses its default local archive path. Pacman must be able to validate package signatures under its normal trust policy.
- Session desktop integration is configured only if the projects directory exists. The default is `$HOME/Obsidian/Agora/2 Projects`; set `SESSION_MANAGER_PROJECT_SOURCE` to use another directory. On first configuration, set `AGORA_ROOT` to an existing absolute directory for the launchers' default context.

## Full installer

[`install.sh`](../install.sh) makes the checkout's shell scripts executable, installs packages, applies user and system configuration, and installs local utilities, in that order. It stops at the first failure and does not undo earlier steps. Review the [package list](../packages/install_packages.sh) and [configuration list](../configs/install_configs.sh) before using it.

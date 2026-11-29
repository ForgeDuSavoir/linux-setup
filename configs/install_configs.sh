#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

"$SCRIPT_DIR/git/configure_git.sh"
"$SCRIPT_DIR/default_applications/configure_default_applications.sh"
"$SCRIPT_DIR/app_scaling/install_app_scaling.sh"
"$SCRIPT_DIR/kitty/install_kitty_config.sh"
"$SCRIPT_DIR/hosts/install_hosts.sh"
"$SCRIPT_DIR/logind/configure_logind.sh"
"$SCRIPT_DIR/hypr/install_hyprland_config.sh"
"$SCRIPT_DIR/quickshell/install_quickshell_config.sh"
"$SCRIPT_DIR/quickshell/install_notification_server.sh"
"$SCRIPT_DIR/rofi/install_rofi_config.sh"
if [[ -d "${SESSION_MANAGER_PROJECT_SOURCE:-${HOME}/Obsidian/Agora/2 Projects}" ]]; then
    "$SCRIPT_DIR/session-manager/configure_session_manager.sh"
    bash "$SCRIPT_DIR/obsidian/configure_obsidian.sh"
else
    echo '⚠ Session Manager configuration skipped: Agora projects directory is absent.'
fi
"$SCRIPT_DIR/starship/install_starship_config.sh"
"$SCRIPT_DIR/text-tools/install_text_tools_config.sh"
"$SCRIPT_DIR/neovim/install_neovim_config.sh"
"$SCRIPT_DIR/yazi/install_yazi_config.sh"
"$SCRIPT_DIR/theme/apply_theme.sh"
"$SCRIPT_DIR/thunar/configure_thunar.sh"
"$SCRIPT_DIR/zerotier/configure_zerotier.sh"

"$SCRIPT_DIR/snapper/install_snapper_config.sh"
"$SCRIPT_DIR/topgrade/install_topgrade_config.sh"
"$SCRIPT_DIR/pi/install_photocraft_mcp.sh"
"$SCRIPT_DIR/pi/photocraft/install_photocraft_ai.sh"
"$SCRIPT_DIR/pi/filmcraft/install_filmcraft_ai.sh"

"$SCRIPT_DIR/obs/configure_obs.sh"
#"$SCRIPT_DIR/kdenlive/configure_kdenlive.sh" #Not yet working

echo
echo "✓ All configurations installed successfully."
echo "⚠ A restart is required for systemd-logind to apply the lid-switch configuration."

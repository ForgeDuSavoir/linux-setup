#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"

echo "==> Installing custom scripts..."

bash "${SCRIPT_DIR}/git-push/install_git-push.sh"
bash "${SCRIPT_DIR}/artcraft-release-sync/install_artcraft-release-sync.sh"
bash "${SCRIPT_DIR}/artcraft-release-sync/install_artcraft-installer.sh"

bash "${SCRIPT_DIR}/safe-update/install_safe-update.sh"
bash "${SCRIPT_DIR}/rollback_snapshot.sh/install_rollback-snapshot.sh"

bash "${SCRIPT_DIR}/run-obs-fds/install_run-obs-fds.sh"
bash "${SCRIPT_DIR}/run-obs-gaming/install_run-obs-gaming.sh"

bash "${SCRIPT_DIR}/concat-mp4/install_concat-mp4.sh"
bash "${SCRIPT_DIR}/transcribe-media/install_transcribe-media.sh"
bash "${SCRIPT_DIR}/photocraft-thumbnail/install_photocraft-thumbnail.sh"
bash "${SCRIPT_DIR}/filmcraft-patch-desktop-audio/install_filmcraft-patch-desktop-audio.sh"
bash "${SCRIPT_DIR}/pre-edit/install_vad_model.sh"
bash "${SCRIPT_DIR}/pre-edit/install_pre-edit.sh"
bash "${SCRIPT_DIR}/text-tools/install_text_tools.sh"

echo "✓ Custom scripts installed successfully."
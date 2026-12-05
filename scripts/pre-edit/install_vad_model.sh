#!/usr/bin/env bash
# Opt-in Silero model for pre-edit; no transcription model or GPU required.
set -euo pipefail
model=ggml-silero-v6.2.0.bin
checksum=2aa269b785eeb53a82983a20501ddf7c1d9c48e33ab63a41391ac6c9f7fb6987
dir="$HOME/.local/share/whisper.cpp"
mkdir -p -- "$dir"
if [[ -f "$dir/$model" ]]; then
  printf '%s  %s\n' "$checksum" "$dir/$model" | sha256sum --check
  exit 0
fi
temp="$(mktemp -- "$dir/.pre-edit-vad-model.XXXXXX")"
trap 'rm -f -- "$temp"' EXIT
curl --fail --location --retry 2 --output "$temp" \
    "https://huggingface.co/ggml-org/whisper-vad/resolve/main/$model"
printf '%s  %s\n' "$checksum" "$temp" | sha256sum --check
ln -T -- "$temp" "$dir/$model"
printf '✓ Modèle VAD installé : %s\n' "$dir/$model"

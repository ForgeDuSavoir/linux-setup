#!/usr/bin/env bash
# Real FFmpeg/Auto-Editor/FilmCraft and audio repair, stubbed Silero and notifications.
set -euo pipefail
script="$(realpath -- "$(dirname -- "${BASH_SOURCE[0]}")/pre-edit.sh")"
root="$(mktemp -d)"
trap 'rm -rf -- "$root"' EXIT
export HOME="$root/home" XDG_CONFIG_HOME="$root/config" XDG_DATA_HOME="$root/data" XDG_CACHE_HOME="$root/cache"
export PATH="$root/bin:$PATH" PRE_EDIT_VAD_MODEL="$root/model.bin"
mkdir -p "$HOME" "$root/bin" "$root/media"
printf model >"$PRE_EDIT_VAD_MODEL"
cat >"$root/bin/agora-notify" <<'EOF'
#!/bin/bash
if [[ $1 == capture ]]; then echo global; fi
exit 0
EOF
cat >"$root/bin/whisper-vad-speech-segments" <<'EOF'
#!/bin/bash
set -eu
[[ $* == *'--vad-threshold 0.5 --vad-min-speech-duration-ms 160 --vad-min-silence-duration-ms 600 --vad-speech-pad-ms 0'* ]]
case "${VAD_RESULT:-valid}" in
  empty) echo 'Detected 0 speech segments:' ;;
  invalid) printf 'Detected 2 speech segments:\nSpeech segment 0: start = 100.00, end = 200.00\n' ;;
  valid) printf 'Detected 2 speech segments:\nSpeech segment 0: start = 102.00, end = 202.00\nSpeech segment 1: start = 402.00, end = 502.00\n' ;;
esac
EOF
chmod +x "$root/bin/"*
video="$root/media/clip avec espaces.mkv"
ffmpeg -nostdin -v error -f lavfi -i 'color=c=black:s=320x240:r=25:d=6' \
    -f lavfi -i 'sine=frequency=440:duration=6' -f lavfi -i 'sine=frequency=880:duration=6' \
    -map 0:v -map 1:a -map 2:a -ac 2 -c:v libx264 -c:a aac "$video"
original="$(sha256sum "$video")"
cd -- "$root"
vad_project="$root/clip avec espaces_premontage_vad.fcproj"
vad_wav="$root/clip avec espaces_bureau_vad.wav"
volume_wav="$root/clip avec espaces_bureau.wav"
printf 'existing volume output' >"$volume_wav"
ln -s -- "missing.wav" "$vad_wav"
if bash "$script" --pauses vad "$video"; then
  echo 'Dangling WAV destination incorrectly accepted' >&2; exit 1
fi
[[ -L "$vad_wav" && ! -e "$vad_project" ]]
rm -- "$vad_wav"
for invalid in empty invalid; do
  if VAD_RESULT="$invalid" bash "$script" --pauses vad "$video"; then
    echo 'Empty or incomplete VAD output incorrectly succeeded' >&2; exit 1
  fi
  [[ ! -e "$vad_project" && ! -e "$vad_wav" ]]
done
# A bare invocation from another directory must publish both files in the CWD.
bash "$script" "$video"
[[ -s "$vad_project" && -s "$vad_wav" ]]
[[ $(<"$volume_wav") == 'existing volume output' ]]
[[ ! -e "$root/media/clip avec espaces_premontage_vad.fcproj" ]]
[[ ! -d "$root/media/clip avec espaces_premontage_vad" ]]
[[ -z $(find "$root" "$root/media" -maxdepth 1 -name '*pre-edit-vad.*' -print -quit) ]]
filmcraft-cli --project "$vad_project" exec media.findMissing | jq -e '.missing == []' >/dev/null
filmcraft-cli --project "$vad_project" inspect sequence | jq -e '
  .durationFrames == 80 and (.audio | length) == 3 and
  ([.video[0].items[] | [.sourceIn, .sourceOut] | map(. / 254016000000)] == [[0.72, 2.32], [3.72, 5.32]])
' >/dev/null
before="$(sha256sum "$vad_project" "$vad_wav")"
if bash "$script" --pauses vad "$video"; then
  echo 'Existing output incorrectly accepted' >&2; exit 1
fi
status=0
bash "$script" --pauses transcript "$video" || status=$?
[[ $status == 2 ]]
[[ $(sha256sum "$vad_project" "$vad_wav") == "$before" && $(sha256sum "$video") == "$original" ]]

# If relinking fails after the WAV was published, no partial pair is left.
export REAL_FILMCRAFT_CLI="$(command -v filmcraft-cli)"
cat >"$root/bin/filmcraft-cli" <<'EOF'
#!/bin/bash
if [[ "$1" == --project && "${2##*/}" == .pre-edit-vad.*.fcproj && "${3:-}" == --save && "${4:-}" == run ]]; then
  exit 1
fi
exec "$REAL_FILMCRAFT_CLI" "$@"
EOF
chmod +x "$root/bin/filmcraft-cli"
cd -- "$root/media"
if bash "$script" "${video##*/}"; then
  echo 'Relink failure incorrectly accepted' >&2; exit 1
fi
[[ ! -e "${vad_project##*/}" && ! -e "${vad_wav##*/}" ]]
[[ -z $(find . -maxdepth 1 -name '*pre-edit-vad.*' -print -quit) ]]
rm -- "$root/bin/filmcraft-cli"

# Same-directory invocation, as used by the OBS hooks.
bash "$script" "${video##*/}"
[[ -s "${vad_project##*/}" && -s "${vad_wav##*/}" ]]
filmcraft-cli --project "${vad_project##*/}" exec media.findMissing | jq -e '.missing == []' >/dev/null
[[ $(sha256sum "$video") == "$original" ]]
echo 'VAD pre-edit: exact ranges, output location, no overwrite and rollback passed.'

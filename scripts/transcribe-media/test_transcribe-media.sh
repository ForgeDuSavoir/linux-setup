#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
TMP="$(mktemp -d -t transcribe-media-test-XXXXXX)"
trap 'rm -rf -- "$TMP"' EXIT
mkdir -p "$TMP/bin" "$TMP/home/.config/text-tools" "$TMP/media"

model="$TMP/model.bin"
touch "$model"
cat > "$TMP/home/.config/text-tools/config.sh" <<EOF
WHISPER_MODEL='$model'
WHISPER_LANGUAGE='fr'
EOF
cat > "$TMP/bin/ffmpeg" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
printf '%s\n' "$@" > "$TEST_LOG/ffmpeg"
touch "${!#}"
EOF
cat > "$TMP/bin/whisper-cli" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
base=''
while [[ $# -gt 0 ]]; do
    case "$1" in
        --output-file) base="$2"; shift 2 ;;
        *) shift ;;
    esac
done
printf 'Texte transcrit.\n' > "${base}.txt"
EOF
cat > "$TMP/bin/agora-notify" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
if [[ "$1" == capture ]]; then
    printf 'session:11111111-1111-1111-1111-111111111111\n'
else
    printf '%s\n' "$*" >> "$TEST_LOG/notifications"
fi
EOF
chmod +x "$TMP/bin/"*

input="$TMP/media/Clip de test.mp4"
touch "$input"
mkdir -p "$TMP/log" "$TMP/log3"
TEST_LOG="$TMP/log" PATH="$TMP/bin:$PATH" HOME="$TMP/home" XDG_CONFIG_HOME="$TMP/home/.config" "$SCRIPT_DIR/transcribe-media.sh" "$input"
output="$TMP/media/Clip de test_transcript.md"
[[ "$(cat "$output")" == $'# Transcription\n\nTexte transcrit.' ]]
grep -qx -- '-nostdin' "$TMP/log/ffmpeg"
grep -Fqx -- 'send -a Transcription -t 5000 Transcription terminée La transcription est disponible.' "$TMP/log/notifications"
[[ "$(wc -l < "$TMP/log/notifications")" -eq 1 ]]

# A pre-existing transcript is never replaced and still yields one failure notice.
printf 'Original\n' > "$output"
mkdir -p "$TMP/log2"
if TEST_LOG="$TMP/log2" PATH="$TMP/bin:$PATH" HOME="$TMP/home" XDG_CONFIG_HOME="$TMP/home/.config" "$SCRIPT_DIR/transcribe-media.sh" "$input" > /dev/null 2>&1; then
    echo 'Existing transcript was accepted without --force' >&2
    exit 1
fi
[[ "$(cat "$output")" == 'Original' ]]
[[ "$(wc -l < "$TMP/log2/notifications")" -eq 1 ]]
grep -Fqx -- 'send -a Transcription -t 5000 Échec de la transcription La transcription n’a pas pu être créée.' "$TMP/log2/notifications"

TEST_LOG="$TMP/log3" PATH="$TMP/bin:$PATH" HOME="$TMP/home" XDG_CONFIG_HOME="$TMP/home/.config" "$SCRIPT_DIR/transcribe-media.sh" --force "$input"
[[ "$(cat "$output")" == $'# Transcription\n\nTexte transcrit.' ]]
[[ "$(wc -l < "$TMP/log3/notifications")" -eq 1 ]]
grep -Fqx -- 'send -a Transcription -t 5000 Transcription terminée La transcription est disponible.' "$TMP/log3/notifications"

echo '✓ transcribe-media tests passed (audio extraction, Markdown publication, no overwrite, one session-aware completion notification).'

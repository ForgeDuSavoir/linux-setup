#!/usr/bin/env bash
# Transcribe one local audio or video file to a Markdown file alongside it.
set -euo pipefail

usage() {
    echo "Usage: transcribe-media [--force] FILE" >&2
}

force=false
case "${1:-}" in
    --force)
        force=true
        shift
        ;;
esac
if [[ $# -ne 1 ]]; then
    usage
    exit 2
fi

input="$1"
if [[ ! -f "$input" ]]; then
    echo "✗ File not found: $input" >&2
    exit 1
fi

for command in ffmpeg whisper-cli agora-notify; do
    if ! command -v "$command" >/dev/null 2>&1; then
        echo "✗ Required command not found: $command" >&2
        exit 1
    fi
done

# Capture once before the potentially long processing work. The completion
# notification must retain this context even if the displayed session changes.
AGORA_NOTIFICATION_CONTEXT="$(agora-notify capture 2>/dev/null || printf 'global')"
export AGORA_NOTIFICATION_CONTEXT

notify_completion() {
    local status="$?"
    trap - EXIT
    if [[ -n "${temp_dir:-}" ]]; then
        rm -rf -- "$temp_dir"
    fi
    if [[ "$status" -eq 0 ]]; then
        agora-notify send -a 'Transcription' -t 5000 \
            'Transcription terminée' 'La transcription est disponible.' >/dev/null 2>&1 || true
    else
        agora-notify send -a 'Transcription' -t 5000 \
            'Échec de la transcription' 'La transcription n’a pas pu être créée.' >/dev/null 2>&1 || true
    fi
    exit "$status"
}
trap notify_completion EXIT

config_file="${XDG_CONFIG_HOME:-$HOME/.config}/text-tools/config.sh"
if [[ ! -r "$config_file" ]]; then
    echo "✗ Whisper configuration not found: $config_file" >&2
    exit 1
fi
# Shared, user-managed text-tools configuration: model and transcription language.
# shellcheck disable=SC1090
source "$config_file"
if [[ ! -f "${WHISPER_MODEL:-}" ]]; then
    echo "✗ Whisper model not found: ${WHISPER_MODEL:-<unset>}" >&2
    exit 1
fi
if [[ -z "${WHISPER_LANGUAGE:-}" ]]; then
    echo "✗ WHISPER_LANGUAGE is not configured." >&2
    exit 1
fi

input_dir="$(cd -- "$(dirname -- "$input")" && pwd -P)"
input_name="$(basename -- "$input")"
stem="${input_name%.*}"
if [[ "$stem" == "$input_name" || -z "$stem" ]]; then
    stem="$input_name"
fi
output="${input_dir}/${stem}_transcript.md"

if [[ -e "$output" && "$force" != true ]]; then
    echo "✗ Refusing to overwrite existing transcript: $output" >&2
    echo "  Use --force to replace it explicitly." >&2
    exit 1
fi

temp_dir="$(mktemp -d "${TMPDIR:-/tmp}/transcribe-media.XXXXXX")"
audio_file="${temp_dir}/audio.wav"
temp_base="$(mktemp "${input_dir}/.${stem}_transcript.tmp.XXXXXX")"
rm -f -- "$temp_base"

# whisper-cli accepts only audio formats. FFmpeg also validates that the source
# has an audio stream and normalizes it to the WAV format used by Whisper.
echo "==> Extracting audio..."
ffmpeg -nostdin -v error -i "$input" -map 0:a:0 -vn -ac 1 -ar 16000 -c:a pcm_s16le "$audio_file"

echo "==> Transcribing..."
whisper-cli --model "$WHISPER_MODEL" --language "$WHISPER_LANGUAGE" \
    --output-txt --output-file "$temp_base" "$audio_file"

text_file="${temp_base}.txt"
if [[ ! -s "$text_file" ]]; then
    echo "✗ Whisper did not create a transcript." >&2
    exit 1
fi

markdown_file="${temp_base}.md"
{
    printf '# Transcription\n\n'
    cat -- "$text_file"
    printf '\n'
} > "$markdown_file"

if [[ "$force" == true ]]; then
    mv -f -- "$markdown_file" "$output"
else
    # Same-directory hard link publication refuses a competing output rather
    # than overwriting it between the initial check and publication.
    if ! ln -- "$markdown_file" "$output"; then
        echo "✗ Refusing to overwrite existing transcript: $output" >&2
        exit 1
    fi
    rm -f -- "$markdown_file"
fi
rm -f -- "$text_file"

echo "✓ Transcript created: $output"

# Transcribe media

`transcribe-media` converts one local audio or video file to Markdown beside the
source:

```text
Interview.mp4 → Interview_transcript.md
```

It extracts and normalizes the first audio stream with FFmpeg, then calls
`whisper-cli` with the shared `text-tools` model and language configuration.
The output is published only after a successful transcription. Existing output
is refused unless `--force` is supplied.

```sh
transcribe-media /path/to/Interview.mp4
transcribe-media --force /path/to/Interview.mp4
```

The script captures the Agora session context once before processing with
`agora-notify capture`. It sends exactly one generic, session-aware desktop
notification when it exits: success or failure. Its body contains neither a
source path nor transcription content. Capture failure deliberately falls back
to the explicit global context; notification-send failure does not change the
transcription result and is not retried.

Install it with:

```sh
bash scripts/transcribe-media/install_transcribe-media.sh
```

Run the isolated regression test with:

```sh
bash scripts/transcribe-media/test_transcribe-media.sh
```

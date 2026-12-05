#!/usr/bin/env bash

set -euo pipefail

# -------- CONFIG --------
AUTOEDITOR="auto-editor"

# Piste utilisée pour la détection (ta voix dans OBS)
EDIT_EXPR='(audio:threshold=-15dB,stream=0)'

# Auto-Editor exporte en XML Premiere (FCP 7), importable dans FilmCraft.
# ------------------------

MODE=vad
if [[ ${1:-} == --pauses ]]; then
  MODE=${2:-}
  if [[ $# -ge 2 ]]; then shift 2; fi
fi
if [[ $# -ne 1 || ( "$MODE" != volume && "$MODE" != vad ) ]]; then
  echo 'Usage: pre-edit [--pauses volume|vad] <video.mkv>' >&2
  exit 2
fi

INPUT="$1"

if [ ! -f "$INPUT" ]; then
  echo "Erreur : fichier introuvable -> $INPUT"
  exit 1
fi

# Freeze the origin before starting the pre-edit. An OBS recording
# hook may already have captured it at RECORDING_STARTED; keep that value.
if command -v agora-notify >/dev/null 2>&1; then
  AGORA_NOTIFICATION_CONTEXT="$(agora-notify capture)" || AGORA_NOTIFICATION_CONTEXT=global
else
  AGORA_NOTIFICATION_CONTEXT=global
fi
export AGORA_NOTIFICATION_CONTEXT

BASENAME="$(basename "$INPUT")"
BASENAME="${BASENAME%.*}"
FILMCRAFT_XML="${BASENAME}_premontage.xml"
FILMCRAFT_PROJECT="${BASENAME}_premontage.fcproj"

notify() {
  if command -v agora-notify >/dev/null 2>&1; then
    agora-notify send "$@" || true
  elif command -v notify-send >/dev/null 2>&1; then
    notify-send "$@" || true  # Untagged/global compatibility fallback.
  fi
}

filmcraft_failed() {
  echo "❌ FilmCraft : $1" >&2
  notify "⚠️ Pré-montage FilmCraft échoué" "$1"
  exit 1
}

# Le CLI Silero donne ses bornes en centisecondes. Vérifier la sortie avant
# d'envoyer à Auto-Editor les plages à garder (secondes, marge de 0,3 s).
vad_keep_ranges() {
  LC_ALL=C awk -v pad=30 '
    /^Detected [0-9]+ speech segments:$/ { expected = $2; headers++; next }
    /^Speech segment / {
      if ($0 !~ /^Speech segment [0-9]+: start = [0-9]+([.][0-9]+)?, end = [0-9]+([.][0-9]+)?$/) {
        invalid = 1; next
      }
      start = $6 + 0; end = $9 + 0
      if (start < previous_end || end <= start) invalid = 1
      previous_end = end
      count++
      printf "%.3fs,%.3fs\n", (start > pad ? start - pad : 0) / 100, (end + pad) / 100
    }
    END { if (headers != 1 || count == 0 || count != expected || invalid) exit 1 }
  ' "$1"
}

# En mode VAD, publier ensemble le projet et son WAV bureau.
vad_pre_edit() (
  local input source stem name parent destination work='' project movie desktop model tool
  local imported result params pauses failure='préparation du mode VAD échouée'
  local -a keep_ranges=()
  trap 'status=$?; if [[ -n "$work" ]]; then cd /; rm -rf -- "$work" || true; fi; if (( status != 0 )); then filmcraft_failed "$failure"; fi' EXIT
  trap 'exit 130' INT
  trap 'exit 143' TERM

  for tool in "$AUTOEDITOR" ffmpeg whisper-vad-speech-segments filmcraft-cli filmcraft-patch-desktop-audio jq; do
    if ! command -v "$tool" >/dev/null 2>&1; then
      failure="commande introuvable : $tool"
      exit 1
    fi
  done
  model="${PRE_EDIT_VAD_MODEL:-$HOME/.local/share/whisper.cpp/ggml-silero-v6.2.0.bin}"
  if [[ ! -r "$model" || ! -s "$model" ]]; then
    failure="modèle VAD introuvable : $model (voir scripts/pre-edit/README.md)"
    exit 1
  fi
  model="$(realpath -e -- "$model")"
  input="$(realpath -e -- "$INPUT")"
  parent="$(dirname -- "$input")"
  source="$(basename -- "$input")"
  stem="${source%.*}"
  name="${stem}_premontage_vad"
  destination="$parent/$name"
  project="$name.fcproj"
  desktop="${stem}_bureau.wav"
  if [[ -e "$destination" || -L "$destination" ]]; then
    failure="le résultat existe déjà : $destination"
    exit 1
  fi

  echo "▶ Pré-montage VAD : $input"
  work="$(mktemp -d -- "$parent/.pre-edit-vad.XXXXXX")"
  cd -- "$work"
  failure='extraction de la piste micro échouée'
  echo '▶ Extraction du micro OBS…'
  ffmpeg -nostdin -v error -i "$input" -map 0:a:0 -vn \
    -af aresample=async=1:first_pts=0 -ac 1 -ar 16000 -c:a pcm_s16le "$work/mic.wav"
  failure='détection de voix Silero échouée'
  echo '▶ Détection de voix Silero (sans transcription)…'
  LC_ALL=C whisper-vad-speech-segments --vad-model "$model" --vad-threshold 0.5 \
    --vad-min-speech-duration-ms 160 --vad-min-silence-duration-ms 600 \
    --vad-speech-pad-ms 0 --no-prints --file "$work/mic.wav" >"$work/vad.txt"
  failure='Silero n’a fourni aucune plage de voix exploitable ; aucun projet créé'
  vad_keep_ranges "$work/vad.txt" >"$work/keep.txt"
  mapfile -t keep_ranges <"$work/keep.txt"
  pauses="${#keep_ranges[@]} plage(s) de voix détectée(s)"

  # Alias temporaire sans copie des rushes : le correctif bureau exige que
  # l'enregistrement et le projet soient dans le même dossier.
  ln -- "$input" "$PWD/$source"
  failure='création de la séquence FilmCraft échouée'
  # Partir d'une timeline entièrement coupée et ne réintégrer que les
  # plages du VAD. Ni analyse du volume ni lissage supplémentaire.
  "$AUTOEDITOR" "$PWD/$source" --edit all --margin 0 --smooth 0 \
    --add-in "${keep_ranges[@]}" --export premiere -o "$work/base.xml" --no-open
  imported="$(filmcraft-cli --save-as "$project" import "$work/base.xml")"
  jq -e '(.errors | length) == 0 and (.sequences | length) == 1 and ([.documents[]?.offlineMedia[]?] | length) == 0' <<< "$imported" >/dev/null
  movie="$(filmcraft-cli --project "$project" inspect project \
    | jq -er '[.root.children[] | select(.type == "Movie") | .item] | if length == 1 then .[0] else empty end')"

  failure='préparation du son du bureau échouée'
  filmcraft-patch-desktop-audio "./$source" "./$project" >"$work/desktop.log" || { printf '%s\n' "$(<"$work/desktop.log")" >&2; exit 1; }
  [[ -s "$desktop" ]]
  # Le correctif relie déjà le WAV par son nom. Après publication, la vidéo
  # originale sera un niveau au-dessus du projet ; garder ce chemin relatif.
  failure='liaison de la vidéo originale échouée'
  params="$(jq -nc --argjson item "$movie" --arg path "../$source" '{item:$item,path:$path}')"
  result="$(filmcraft-cli --project "$project" --save exec media.relink "$params")"
  jq -e --arg path "../$source" '([.relinked[] | select(.path == $path)] | length) == 1 and (.remaining | length) == 0' <<< "$result" >/dev/null
  rm -- "$PWD/$source"

  failure='renommage de la séquence FilmCraft échoué'
  params="$(jq -nc --arg name "$name" '{name:$name}')"
  filmcraft-cli --project "$project" --save exec sequence.settings "$params" >/dev/null

  failure='le projet possède des médias manquants ou des pistes désynchronisées'
  # Le dossier de travail et le dossier public ont le même parent.
  filmcraft-cli --project "$work/$project" exec media.findMissing | jq -e '.missing == []' >/dev/null
  filmcraft-cli --project "$work/$project" inspect sequence | jq -e --arg name "$name" '
    def cuts: [.items[] | [.start, .duration, .sourceIn, .sourceOut]];
    select(.name == $name and (.video | length) == 1 and (.audio | length) == 3)
    | (.video[0] | cuts) as $video
    | ($video | length) > 0 and all(.audio[]; cuts == $video)
  ' >/dev/null
  failure='nettoyage des fichiers intermédiaires échoué'
  rm -f -- "$work"/.filmcraft-original-*.fcproj "$work"/..filmcraft-original-*.fcproj.lock \
    "$work/.$project.lock" "$work/mic.wav" "$work/vad.txt" "$work/keep.txt" \
    "$work/desktop.log" "$work/base.xml"
  cd -- "$parent"
  failure="impossible de publier le résultat : $destination"
  mv -T --update=none-fail -- "$work" "$destination"
  work=''
  echo "✅ Projet FilmCraft généré : $destination/$project ($pauses)"
  notify '🎬 Pré-montage VAD terminé' "$name : $pauses"
)

if [[ "$MODE" == vad ]]; then
  vad_pre_edit
  exit 0
fi

echo "▶ Pré-montage en cours..."
echo "  Fichier   : $INPUT"
echo "  FilmCraft : $FILMCRAFT_PROJECT"

if ! command -v filmcraft-cli >/dev/null 2>&1 || ! command -v jq >/dev/null 2>&1; then
  filmcraft_failed "filmcraft-cli ou jq introuvable"
fi

if ! "$AUTOEDITOR" "$INPUT" \
  --edit "$EDIT_EXPR" \
  --margin 0.3s \
  --when-silent cut \
  --when-normal nil \
  --export premiere \
  -o "$FILMCRAFT_XML" \
  --no-open; then
  filmcraft_failed "export XML Premiere échoué"
fi

if [[ ! -s "$FILMCRAFT_XML" ]]; then
  filmcraft_failed "export XML Premiere absent ou vide"
fi

# L'XML référence la vidéo originale ; FilmCraft importe les coupes et sauvegarde un .fcproj.
IMPORT_PARAMS="$(jq -nc --arg path "$(realpath "$FILMCRAFT_XML")" '{paths:[$path]}')"
if ! IMPORT_RESULT="$(filmcraft-cli --save-as "$FILMCRAFT_PROJECT" exec file.import "$IMPORT_PARAMS")"; then
  filmcraft_failed "import XML échoué"
fi
if ! jq -e '(.errors | length) == 0 and (.sequences | length) > 0 and ([.documents[]?.offlineMedia[]?] | length) == 0' <<< "$IMPORT_RESULT" >/dev/null \
   || [[ ! -s "$FILMCRAFT_PROJECT" ]]; then
  echo "$IMPORT_RESULT" >&2
  filmcraft_failed "import incomplet (erreurs ou médias manquants)"
fi

# FilmCraft importe l'XML avec un chemin absolu. Relier à nouveau la vidéo par
# son nom, depuis le dossier du projet, pour enregistrer un chemin relatif.
SOURCE_NAME="$(basename "$INPUT")"
if [[ ! -f "$SOURCE_NAME" || "$(realpath "$INPUT")" != "$(realpath "$SOURCE_NAME")" ]]; then
  filmcraft_failed "la vidéo doit se trouver dans le même dossier que le projet FilmCraft"
fi
if ! MEDIA_ITEM="$(filmcraft-cli --project "$FILMCRAFT_PROJECT" inspect project \
  | jq -er '[.root.children[]? | select(.type == "Movie" or .type == "Audio") | .item] | if length == 1 then .[0] else empty end')"; then
  filmcraft_failed "impossible d'identifier l'unique média source à relier"
fi
RELINK_PARAMS="$(jq -nc --argjson item "$MEDIA_ITEM" --arg path "$SOURCE_NAME" '{item:$item,path:$path}')"
if ! RELINK_RESULT="$(filmcraft-cli --project "$FILMCRAFT_PROJECT" --save exec media.relink "$RELINK_PARAMS")"; then
  filmcraft_failed "liaison relative du média échouée"
fi
if ! jq -e --arg path "$SOURCE_NAME" '([.relinked[]? | select(.path == $path)] | length) == 1 and (.remaining | length) == 0' <<< "$RELINK_RESULT" >/dev/null \
   || ! filmcraft-cli --project "$FILMCRAFT_PROJECT" exec media.findMissing | jq -e '(.missing | length) == 0' >/dev/null; then
  filmcraft_failed "le projet FilmCraft contient encore un média introuvable"
fi

# OBS enregistre deux flux stéréo (micro, bureau). L'import XML peut faire
# rejouer le micro sur les pistes Audio 3-4 : restaurer le bureau sans perdre les coupes.
if ! command -v filmcraft-patch-desktop-audio >/dev/null 2>&1; then
  filmcraft_failed "filmcraft-patch-desktop-audio introuvable"
fi
if ! filmcraft-patch-desktop-audio "$INPUT" "$FILMCRAFT_PROJECT"; then
  filmcraft_failed "correctif du son du bureau échoué ou publication incertaine ; inspecter projet, WAV et sauvegarde signalés avant reprise"
fi

# Le nom d'export par défaut vient de la séquence, pas du nom du projet.
SEQUENCE_NAME="${BASENAME}_premontage"
SEQUENCE_PARAMS="$(jq -nc --arg name "$SEQUENCE_NAME" '{name:$name}')"
if ! filmcraft-cli --project "$FILMCRAFT_PROJECT" --save exec sequence.settings "$SEQUENCE_PARAMS" \
  || ! filmcraft-cli --project "$FILMCRAFT_PROJECT" inspect sequence \
    | jq -e --arg name "$SEQUENCE_NAME" '.name == $name' >/dev/null; then
  filmcraft_failed "renommage de la séquence FilmCraft échoué"
fi

# Nettoyer uniquement l'XML intermédiaire, une fois le projet finalisé.
if ! rm -f -- "$FILMCRAFT_XML"; then
  filmcraft_failed "projet généré, mais impossible de supprimer l'XML intermédiaire : $FILMCRAFT_XML"
fi

echo "✅ Projet FilmCraft généré : $FILMCRAFT_PROJECT (audio corrigé)"
notify "🎬 Pré-montage terminé" "FilmCraft : $FILMCRAFT_PROJECT (audio corrigé)"

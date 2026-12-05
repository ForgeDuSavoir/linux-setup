# Pre-edit OBS dans FilmCraft

`pre-edit VIDEO.mkv` utilise par défaut le mode VAD, comme les hooks OBS
Forge du Savoir et Gaming. `--pauses volume` sélectionne Auto-Editor
(seuil micro de −15 dB, marge de 0,3 s). Pour comparer les deux modes :

```bash
cd '/chemin/vers/la/prise'
pre-edit --pauses volume './prise.mkv'
pre-edit './prise.mkv'  # équivaut à --pauses vad
```

Les deux modes écrivent directement dans le dossier courant. Le mode VAD
crée `prise_premontage_vad.fcproj` et `prise_bureau_vad.wav` sans écraser les
fichiers existants. Les noms distincts permettent de garder aussi le résultat
du mode volume (`prise_premontage.fcproj` et `prise_bureau.wav`).
Le VAD accepte un rush situé ailleurs ; ne pas déplacer le rush ou le WAV
indépendamment du projet, qui les référence par chemin relatif. Les deux
modes visent les prises OBS avec deux flux audio stéréo, micro puis bureau.

## Détection vocale Silero sans transcription

Le setup complet installe le modèle Silero (environ 865 Kio). Pour mettre à
jour uniquement le pré-montage et les hooks OBS sur une machine déjà configurée :

```bash
bash scripts/pre-edit/install_vad_model.sh
bash scripts/pre-edit/install_pre-edit.sh
bash configs/obs/configure_obs.sh --scripts-only
```

`--pauses vad` utilise `whisper-vad-speech-segments` (fourni par `whisper-cpp`)
avec Silero 6.2.0, sur CPU. Il ne transcrit pas et n’utilise pas le modèle de
dictée. `PRE_EDIT_VAD_MODEL` permet de changer le chemin du modèle.

Silero analyse uniquement le micro (premier flux OBS), avec un seuil de 0,5,
une durée minimale de voix de 160 ms et une pause interne minimale de 600 ms.
Le script conserve 0,3 s de marge de chaque côté des plages de voix. Il coupe
aussi avant la première plage et après la dernière, hors marge. S’il ne détecte
aucune voix, il ne crée pas de projet. Auto-Editor exporte en XML les plages
à garder, sans mesurer le volume, et le correctif audio habituel restaure le
son du bureau. Les mêmes vérifications de synchronisation sont appliquées.

Tests d’intégration sur vidéo synthétique (vrai FilmCraft et correctif audio,
Silero simulé) : `bash scripts/pre-edit/test_vad.sh`.

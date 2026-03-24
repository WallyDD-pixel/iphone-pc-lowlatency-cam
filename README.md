# iPhone -> PC Low-Latency Cam

Application personnelle pour utiliser un iPhone comme camera de stream avec latence minimale et chauffe reduite.

## Architecture

- iPhone: `Swift` + `AVFoundation` + `VideoToolbox` (H.264 hardware).
- PC Windows: receiver `C++` (UDP + decode H.264 avec FFmpeg en `d3d11va` quand dispo).
- Webcam virtuelle: sortie vers `OBS` puis `OBS Virtual Camera`.

## Dossiers

- `docs/protocol.md`: spec reseau faible latence.
- `ios/App`: code source iOS (capture + encode + envoi UDP, sans preview).
- `windows/receiver`: receiver C++ + statistiques temps reel.
- `windows/obs`: script de bridge pour lancer OBS virtual camera.

## Demarrage rapide

1. Compiler le receiver Windows (`windows/receiver`).
2. Lancer le receiver:
   - `receiver.exe --listen-port 5000 --obs-width 1920 --obs-height 1080`
   - (`--feedback-port` optionnel, sinon `listen-port + 1`)
3. Build l'app iOS et configurer IP/port du PC.
4. Démarrer le stream depuis iPhone.
5. Dans OBS:
   - Ajouter une source `Media Source` ou `Window Capture` selon sortie choisie.
   - Activer `Start Virtual Camera`.

## Reglages anti-chauffe inclus

- Pas de preview video locale.
- Limite FPS + adaptation auto (`1080p30 -> 720p30 -> 720p24`) selon temperature.
- Desactivation HDR/stabilisation.
- Bitrate adapte selon reseau/perte.

## Test rapide sur Mac (UI locale)

Pour tester iPhone -> Mac sans `tcpdump`, lancer:

```bash
python3 tools/mac_udp_test_gui.py
```

Fonctions:

- ecoute UDP video sur un port (par defaut `5000`) avec stats temps reel
- affichage du dernier sender (IP:port)
- envoi manuel de feedback UDP vers l'iPhone (`port + 1`, par defaut `5001`)
- payload QR auto `ipcam://IP_DU_MAC:PORT_VIDEO` + copie presse-papiers

Pour afficher l'image QR directement dans l'UI (optionnel):

```bash
pip3 install qrcode[pil]
```

## Configuration via QR (iPhone)

L'app iPhone supporte un scan QR pour remplir `PC IP` + `Port`.

Formats acceptes dans le QR:

- `192.168.1.42:5000`
- `ipcam://192.168.1.42:5000`

## Generer le projet iOS automatiquement

Depuis le dossier `ios`:

```bash
brew install xcodegen
xcodegen generate
open LowLatencyCam.xcodeproj
```

Si tu avais deja ouvert le projet avant modification, regenere puis re-ouvre:

```bash
cd ios
xcodegen generate
open LowLatencyCam.xcodeproj
```

Puis dans Xcode:

- Selectionner ton iPhone comme device
- `Signing & Capabilities` -> cocher `Automatically manage signing` + choisir ton Team
- Run

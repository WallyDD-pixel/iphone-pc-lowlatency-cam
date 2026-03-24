# Receiver Windows (C++)

Receiver UDP faible latence pour flux H.264 venant de l'iPhone.

## Prerequis

- Windows 10/11
- Visual Studio Build Tools (C++)
- CMake 3.20+
- FFmpeg dev libs (`libavcodec`, `libavformat`, `libavutil`, `libswscale`)

## Build

```powershell
cmake -S . -B build -G "Visual Studio 17 2022"
cmake --build build --config Release
```

## Execution

```powershell
.\build\Release\receiver.exe --listen-port 5000 --obs-width 1920 --obs-height 1080
```

Options utiles:

- `--listen-port <port>`: port UDP video entrant (defaut `5000`)
- `--feedback-port <port>`: port UDP retour vers l'iPhone (defaut `listen-port + 1`)
- `--obs-width <px>` / `--obs-height <px>`: resolution cible preferee envoyee dans le feedback adaptatif

Validation des arguments:

- les ports doivent etre entre `1` et `65535`
- `--obs-width` doit etre entre `320` et `7680`
- `--obs-height` doit etre entre `240` et `4320`
- les arguments inconnus ou incomplets retournent une erreur + affichent l'aide

Le receiver:
- reassemble les paquets UDP en frame.
- decode en H.264.
- affiche statistiques (packets, frames, drops, loss).
- envoie feedback vers l'iPhone sur `port+1` (par defaut 5001).

## Note virtual cam

Le receiver est le moteur de decode + stats. Pour la webcam virtuelle universelle:
- ouvrir OBS
- consommer la sortie video issue du receiver
- activer `Start Virtual Camera`

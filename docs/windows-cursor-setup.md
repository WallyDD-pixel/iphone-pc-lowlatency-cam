# Setup Windows + Cursor (PC)

Ce fichier resume les etapes pour ouvrir ce depot dans **Cursor** sur ton PC Windows et compiler le **receiver** UDP.

## 1. Ouvrir le depot dans Cursor

1. Installe **Cursor** sur Windows si ce n'est pas deja fait.
2. **Clone** le repo (ou copie le dossier du projet) sur le PC, par exemple :
   - `git clone <url-du-repo> iphone-pc-lowlatency-cam`
3. Dans Cursor : **File → Open Folder** et choisis le dossier `iphone-pc-lowlatency-cam`.

Tu peux garder ce fichier ouvert dans l'editor pour suivre les etapes.

## 2. Prerequis (receiver C++)

Le receiver (`windows/receiver`) utilise **CMake** et **FFmpeg** via **pkg-config** (`CMakeLists.txt`).

Installe au minimum :

- **Visual Studio 2022** (ou **Build Tools**) avec la charge de travail **Desktop development with C++**
- **CMake** 3.20+ (optionnel si tu utilises uniquement le CMake integre a VS, mais pratique en ligne de commande)
- **FFmpeg** en version **dev** (headers + `.lib`) + **pkg-config** operationnel sur Windows

Approche courante sous Windows : **MSYS2** (MINGW64), puis paquets du style `mingw-w64-x86_64-ffmpeg`, `mingw-w64-x86_64-pkg-config`, et lancer `cmake` / le build depuis l'environnement qui expose `PKG_CONFIG_PATH` correctement.

Si `cmake` ne trouve pas FFmpeg : verifie que `pkg-config --libs libavcodec` fonctionne dans le **meme terminal** que celui ou tu lances CMake.

## 3. Compiler le receiver

Ouvre un terminal dans Cursor (**Terminal → New Terminal**), puis :

```powershell
cd windows\receiver
cmake -S . -B build -G "Visual Studio 17 2022"
cmake --build build --config Release
```

L'executable attendu : `windows\receiver\build\Release\receiver.exe` (chemin peut varier selon ta config).

## 4. Lancer le receiver

```powershell
.\build\Release\receiver.exe --listen-port 5000 --obs-width 1920 --obs-height 1080
```

Tu dois voir une ligne du type :

`receiver config: listenPort=5000 feedbackPort=5001 obsTarget=1920x1080`

Puis des stats (`packets=`, `frames=`, etc.) quand l'iPhone envoie.

Options utiles :

- `--listen-port` : port UDP video (defaut `5000`)
- `--feedback-port` : port retour vers l'iPhone (defaut `listen-port + 1`)
- `--obs-width` / `--obs-height` : resolution cible dans le feedback adaptatif

Aide : `receiver.exe --help`

## 5. Reseau et pare-feu

- iPhone et PC sur le **meme Wi-Fi**
- Dans l'app iPhone : **IP du PC** + **port** = ceux du receiver (souvent `5000`)
- Si aucun paquet n'arrive : **Pare-feu Windows** → autoriser **UDP entrant** sur le port video pour `receiver.exe`

## 6. Webcam virtuelle (Zoom / Meet / Discord)

Le receiver decode et affiche des **stats** en console. Pour une webcam systeme :

- voir `windows/obs/README.md` (OBS + Virtual Camera)

## 7. Rappel Mac vs Windows

- **Mac** : test rapide avec `python3 tools/mac_udp_test_gui.py` (pas de `receiver.exe`)
- **Windows** : `receiver.exe` dans `windows/receiver`

## 8. Si le build echoue

Copie-colle dans une conversation Cursor (ou issue) :

- la sortie complete de `cmake` et de `cmake --build`
- le resultat de `pkg-config --modversion libavcodec` (si disponible)

Cela permet d'ajuster les chemins FFmpeg / pkg-config pour ton installation Windows.

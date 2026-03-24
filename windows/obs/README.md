# Bridge OBS Virtual Camera

## But

Rendre le flux iPhone disponible dans toutes les apps comme webcam standard.

## Procedure

1. Lancer le receiver C++ (`windows/receiver`).
2. Ouvrir OBS.
3. Ajouter une source correspondant a la sortie du receiver (selon votre integration: texture, fenetre, pipe, ou media source).
4. Cliquer `Start Virtual Camera`.
5. Dans Zoom/Discord/Meet, choisir `OBS Virtual Camera`.

## Script

Utiliser:

```powershell
powershell -ExecutionPolicy Bypass -File .\start_obs_virtualcam.ps1
```

Le script lance OBS rapidement, puis tu actives la camera virtuelle dans l'UI.

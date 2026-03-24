param(
  [string]$ObsExe = "C:\Program Files\obs-studio\bin\64bit\obs64.exe",
  [string]$SceneCollection = "iPhoneCam"
)

if (-not (Test-Path $ObsExe)) {
  Write-Error "OBS introuvable: $ObsExe"
  exit 1
}

Write-Host "Lancement OBS..."
Start-Process -FilePath $ObsExe -ArgumentList "--collection `"$SceneCollection`" --minimize-to-tray"

Write-Host "Ensuite dans OBS:"
Write-Host "1) Verifier la source video provenant du receiver."
Write-Host "2) Cliquer Start Virtual Camera."

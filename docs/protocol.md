# Protocole UDP faible latence

## Objectif

Transporter des NALU H.264 en minimisant la latence et le buffering.

## Transport

- UDP unicast iPhone -> PC.
- Socket non bloquante.
- Taille max datagramme cible: 1200 bytes (evite fragmentation IP en pratique).

## Packetisation

Chaque datagramme contient un en-tete fixe, puis payload H.264 (fragment si necessaire).

```text
0               4               8              12
+---------------+---------------+---------------+
| Magic "IPCM"  | Version (u8)  | Flags (u8)    |
+---------------+---------------+---------------+
| StreamId (u16)| FrameId (u32)                 |
+---------------+---------------+---------------+
| PacketId (u16)| PacketCount(u16)              |
+---------------+---------------+---------------+
| PtsUs (u64)                                   |
+-----------------------------------------------+
| Payload (bytes)                               |
+-----------------------------------------------+
```

## Flags

- bit0: keyframe (IDR)
- bit1: config (SPS/PPS)
- bit2: end of frame

## Strategie latence

- Pas de retransmission.
- Buffer de jitter tres court cote PC (1 frame max).
- Drop immediat des frames trop anciennes.
- Priorite aux keyframes lors des pertes severes.

## Controle thermique/reseau (retour PC -> iPhone)

Canal UDP retour optionnel avec message compact:

- `targetBitrateKbps`
- `targetFps`
- `targetWidth`
- `targetHeight`
- `lossPct`
- `rttMs`

L'iPhone applique ces cibles graduellement (pas de sauts brutaux).

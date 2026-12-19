# Rainforest recordings

Each of these four contributors released the listed recording under [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/). The Freesound detail pages linked below each showed “Creative Commons 0” on 2026-12-19. The files in this directory contain only the excerpts used by the game. They are local, 24 kHz, 16-bit FLAC transcodes of the public high-quality MP3 previews linked on the sound pages. Times are in seconds from the beginning of each decoded preview.

| Source excerpt | Recording and author | Download | Time ranges |
| --- | --- | --- | --- |
| `canopy.flac` | [Forest atmosphere in the morning, Amazon rainforest](https://freesound.org/people/felix.blume/sounds/676675/) by felix.blume | [HQ MP3](https://cdn.freesound.org/previews/676/676675_1661766-hq.mp3) | 2–37 |
| `birds.flac` | [Birds in Rainforest – Volcanoes National Park (Hawaii) 1](https://freesound.org/people/coalcon/sounds/636072/) by coalcon | [HQ MP3](https://cdn.freesound.org/previews/636/636072_3320549-hq.mp3) | 1–4, 19–21, 27–29, joined in order |
| `valley.flac` | [Night valley jungle](https://freesound.org/people/aurelien.leveque/sounds/417532/) by aurelien.leveque, Sierra Mazateca, Mexico | [HQ MP3](https://cdn.freesound.org/previews/417/417532_2530593-hq.mp3) | 2–42 |
| `frogs.flac` | [Frogs croaking & crickets at night in jungle swamp Africa](https://freesound.org/people/mycompasstv/sounds/462889/) by mycompasstv, Ulusaba, South Africa | [HQ MP3](https://cdn.freesound.org/previews/462/462889_3902754-hq.mp3) | 3–17 |

Run `python3 art/scripts/build_forest_audio.py` from the repository root with NumPy and SoundFile installed. This regenerates the two stereo WAVs offline. The game needs only the WAVs.

The day mix combines the morning foliage and insects with three separated bird phrases. The night mix combines the valley recording with two softer groups of frogs. The mixes reduce rumble and persistent insect peaks, adjust speed and direction of individual calls, and crossfade the loop boundaries over four and three seconds respectively.

## SHA-256 of the local excerpts

```text
a08dfa57d63aead9ab1393be6749b6b77fe3169cdc622cd2f04097c36f242656  birds.flac
323384a8535db4c8a062ea30dc75f37a86ebe456ab1071066b6b265917542aab  canopy.flac
d6bb10ae64e61a0821a2e11181c44f5dc77031f6b1bc8824d3a7697d34d0e643  frogs.flac
3899167d2c627b7f7ed97d693395e2be89e175f4219176d6efb54bed224e179a  valley.flac
```

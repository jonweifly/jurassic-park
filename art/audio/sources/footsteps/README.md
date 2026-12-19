# Boot sounds

HaelDB released [Footsteps Leather, Cloth, Armor](https://opengameart.org/content/footsteps-leather-cloth-armor) on OpenGameArt with a [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) option. The game uses that option.

These six unmodified Ogg Vorbis files are the first three cloth and leather takes in the [original archive](https://opengameart.org/sites/default/files/footsteps.zip), including its spelling of `step_lth33.ogg`. Retrieved on 2026-12-19. Archive SHA-256 is `94b5155d119d9378315c2b4457c00098d78a36f2a2c436d5145687d1d3bad257`.

Run `python3 art/scripts/build_footsteps.py` from the project root with NumPy and SoundFile installed. It mixes leather contact with a delayed cloth layer, adds original grit, leaf or splash textures, and matches the energy of each footfall. It writes three variations each of `step` (dirt), `step_grass` and `step_water` as mono PCM16 WAV at 44.1 kHz under `godot/assets/audio/`.

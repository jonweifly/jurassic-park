# Island audio

The game loads the checked-in WAVs. Rebuilding the new assets offline uses Python with NumPy and SoundFile. Run each generator from the repository root.

| Generator under art/scripts | Output and sources |
| --- | --- |
| `build_footsteps.py` | Three variants each for earth, vegetation and shallow water. [HaelDB shoe contacts](../../../art/audio/sources/footsteps/README.md) plus surface layers. |
| `build_forest_audio.py` | Stereo day and night loops built from [four field recordings](../../../art/audio/forest/README.md). |
| `build_island_audio.py` | Original surf, stream, tools, bundle, rifle, impact, radio and interface gestures. |
| `build_dinosaur_audio.py` | Four species with two call variants each. [CaveboyTup CC0 sources](../../../art/audio/CREDITS.md). |
| `build_predator_audio.py` | Breath and hiss from the same sources, with original ground impacts and claw textures. |
| `generate_environment_media.py` | Weather and terrain. Requires Pillow as well. |
| `build_thunder_audio.py` | Original procedural near-strike crack (`thunder_crack`) and distant roll (`thunder_roll`). Its own seed leaves `thunder_1/2` untouched. |

`godot/tools/generate_audio.py` retains the remaining prototype sounds. The old day and night oscillators are excluded from the live mix. The aircraft and decoy use `airlift_audio.gd`.

`sound.gd` keeps a 16-voice pool and nine environmental loops. The listener follows the camera's ground focus. Visible actors drive positional effects. `footstep_audio.gd` reads the animation phase of each survivor. `dinosaur_audio.gd` controls call spacing, the closest threat's footsteps and the wildlife lull. Master controls all buses, including interface feedback. Ambience controls environmental loops and thunder. `weather.gd` picks the thunder file and delay from each strike's distance. Effects controls positional cues and the aircraft. Preferences persist to `user://audio.cfg`.

Run `python3 scripts/test-core.py --only audio,environment_audio,airlift_audio,soundscape` on a machine with native audio output. See [the listening guide](../../../docs/development/soundscape-preview.md) for the A/B capture.

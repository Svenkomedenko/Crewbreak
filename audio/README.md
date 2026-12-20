# audio/

Crewbreak ships **no audio files**. Every sound effect and the ambient music
are synthesized at runtime in `scripts/autoload/audio.gd` (AudioStreamWAV
buffers for effects, an AudioStreamGenerator for music). This keeps the web
download small. Drop `.ogg` files here if you want to replace a sound later.

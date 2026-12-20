extends Node
## Sfx autoload: every sound in the game is synthesized in code.
## - Sound effects are rendered once into AudioStreamWAV buffers (cheap to play,
##   work with the web "sample" playback mode and support pitch variation).
## - Ambient music is streamed live through an AudioStreamGenerator.
## Audio is only started after the first user click/tap (browser autoplay rule).

const RATE := 22050
const POOL_SIZE := 14

var unlocked := false
var _streams: Dictionary = {}
var _pool: Array[AudioStreamPlayer] = []
var _pool_index := 0
var _siren: AudioStreamPlayer
var _last_play_time: Dictionary = {}

# Music generator state
var _music_player: AudioStreamPlayer
var _music_playback: AudioStreamGeneratorPlayback
var _music_t := 0.0
var _music_mood := "menu"
var _phases := PackedFloat32Array()
var _pluck_phase := 0.0
var _pluck_freq := 0.0
var _pluck_env := 0.0
var _next_pluck := 1.0
var _lp := 0.0
var _rng := RandomNumberGenerator.new()

const CHORDS := {
	"menu": [[220.0, 261.63, 329.63], [174.61, 220.0, 261.63], [196.0, 246.94, 293.66], [164.81, 207.65, 246.94]],
	"game": [[146.83, 174.61, 220.0], [130.81, 164.81, 196.0], [116.54, 146.83, 174.61], [130.81, 155.56, 196.0]],
	"meeting": [[164.81, 196.0, 246.94], [174.61, 207.65, 261.63], [164.81, 196.0, 233.08], [155.56, 185.0, 233.08]],
}
const PENTA := [440.0, 523.25, 587.33, 659.25, 783.99, 880.0, 1046.5]


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	for n in POOL_SIZE:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)
	_siren = AudioStreamPlayer.new()
	add_child(_siren)
	_music_player = AudioStreamPlayer.new()
	# The generated music cannot be played as a Web Audio "sample", so force
	# regular streamed playback (Godot 4.3+ defaults to samples on the web).
	_music_player.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	add_child(_music_player)
	_phases.resize(9)
	Settings.changed.connect(_on_settings_changed)


## Called once from the "click to start" screen. Builds all sounds and starts music.
func unlock() -> void:
	if unlocked:
		return
	unlocked = true
	_build_all()
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = RATE
	gen.buffer_length = 0.5
	_music_player.stream = gen
	_music_player.play()
	_music_playback = _music_player.get_stream_playback()
	_apply_volumes()


func _on_settings_changed(key: String) -> void:
	if key in ["music_volume", "sound_volume", "*"]:
		_apply_volumes()


func _vol_db(percent: float) -> float:
	if percent <= 0.5:
		return -80.0
	return linear_to_db(percent / 100.0)


func _apply_volumes() -> void:
	_music_player.volume_db = _vol_db(Settings.f("music_volume")) - 4.0
	_siren.volume_db = _vol_db(Settings.f("sound_volume")) - 6.0


func set_music_mood(mood: String) -> void:
	if CHORDS.has(mood):
		_music_mood = mood


## Play a named sound. `pitch` is the base pitch; `vary` adds a random +/- spread
## so repeated sounds never feel identical.
func play(sound: String, pitch := 1.0, vary := 0.06, volume_db := 0.0) -> void:
	if not unlocked or not _streams.has(sound):
		return
	var vol := Settings.f("sound_volume")
	if vol <= 0.5:
		return
	# Avoid machine-gun stacking of the very same sound in one frame.
	var now := Time.get_ticks_msec()
	if _last_play_time.get(sound, -1000) > now - 25:
		return
	_last_play_time[sound] = now
	var p := _pool[_pool_index]
	_pool_index = (_pool_index + 1) % POOL_SIZE
	p.stream = _streams[sound]
	p.pitch_scale = clampf(pitch * (1.0 + _rng.randf_range(-vary, vary)), 0.1, 4.0)
	p.volume_db = _vol_db(vol) + volume_db
	p.play()


## Rising tone helper for progress feedback: each step sounds higher.
func play_step(step: int, sound := "blip") -> void:
	play(sound, pow(2.0, float(step) / 12.0 * 2.0), 0.01)


func start_siren() -> void:
	if unlocked and not _siren.playing and _streams.has("siren"):
		_siren.stream = _streams["siren"]
		_apply_volumes()
		_siren.play()


func stop_siren() -> void:
	_siren.stop()


func vibrate(ms: int) -> void:
	Juice.vibrate(ms)


# ---------------------------------------------------------------------------
# Music generator
# ---------------------------------------------------------------------------

func _process(delta: float) -> void:
	if _music_playback == null:
		return
	var frames := _music_playback.get_frames_available()
	if frames <= 0:
		return
	var chords: Array = CHORDS[_music_mood]
	var buf := PackedVector2Array()
	buf.resize(frames)
	var dt := 1.0 / RATE
	var chord_len := 7.0
	for n in frames:
		_music_t += dt
		var ci := int(_music_t / chord_len) % chords.size()
		var chord: Array = chords[ci]
		var local := fmod(_music_t, chord_len)
		var fade := clampf(local / 1.2, 0.0, 1.0) * clampf((chord_len - local) / 1.2, 0.0, 1.0)
		var s := 0.0
		for k in 3:
			var fr: float = chord[k]
			for d in 3:
				var idx := k * 3 + d
				var det := 1.0 + (float(d) - 1.0) * 0.004
				_phases[idx] = fmod(_phases[idx] + fr * det * dt, 1.0)
				var ph: float = _phases[idx]
				# soft triangle
				s += (4.0 * absf(ph - 0.5) - 1.0) * 0.045
		# slow breathing LFO
		s *= (0.55 + 0.45 * fade) * (0.8 + 0.2 * sin(_music_t * 0.6))
		# sparkling pluck melody
		_next_pluck -= dt
		if _next_pluck <= 0.0:
			_next_pluck = _rng.randf_range(0.6, 2.2) if _music_mood != "meeting" else _rng.randf_range(0.4, 1.0)
			_pluck_freq = PENTA[_rng.randi() % PENTA.size()] * (0.5 if _music_mood == "game" else 1.0)
			_pluck_env = 1.0
		if _pluck_env > 0.001:
			_pluck_phase = fmod(_pluck_phase + _pluck_freq * dt, 1.0)
			s += sin(_pluck_phase * TAU) * _pluck_env * 0.09
			_pluck_env *= 0.99975
		_lp += (s - _lp) * 0.18
		buf[n] = Vector2(_lp, _lp)
	_music_playback.push_buffer(buf)


# ---------------------------------------------------------------------------
# Sound synthesis
# ---------------------------------------------------------------------------

func _env(t: float, dur: float, attack: float) -> float:
	if t < attack:
		return t / maxf(attack, 0.0001)
	return clampf(1.0 - (t - attack) / maxf(dur - attack, 0.0001), 0.0, 1.0)


func _osc(wave: String, ph: float) -> float:
	match wave:
		"square":
			return 1.0 if fmod(ph, 1.0) < 0.5 else -1.0
		"saw":
			return fmod(ph, 1.0) * 2.0 - 1.0
		"tri":
			return 4.0 * absf(fmod(ph, 1.0) - 0.5) - 1.0
		_:
			return sin(ph * TAU)


## Adds a swept tone into `buf` starting at `start` seconds.
func _tone(buf: PackedFloat32Array, start: float, dur: float, f0: float, f1: float, wave := "sine", vol := 0.5, attack := 0.005, curve := 1.0) -> void:
	var s0 := int(start * RATE)
	var n := int(dur * RATE)
	var ph := 0.0
	for k in n:
		var idx := s0 + k
		if idx >= buf.size():
			break
		var t := float(k) / RATE
		var u := t / dur
		var fr := lerpf(f0, f1, pow(u, curve))
		ph += fr / RATE
		var e := _env(t, dur, attack)
		buf[idx] += _osc(wave, ph) * e * e * vol


## Adds filtered noise. `cut` 0..1 is a one-pole low-pass amount (1 = bright).
func _noise(buf: PackedFloat32Array, start: float, dur: float, vol := 0.4, cut0 := 0.5, cut1 := 0.5, attack := 0.002) -> void:
	var s0 := int(start * RATE)
	var n := int(dur * RATE)
	var lp := 0.0
	for k in n:
		var idx := s0 + k
		if idx >= buf.size():
			break
		var t := float(k) / RATE
		var c := lerpf(cut0, cut1, t / dur)
		lp += (_rng.randf_range(-1.0, 1.0) - lp) * c
		var e := _env(t, dur, attack)
		buf[idx] += lp * e * vol


func _make(seconds: float) -> PackedFloat32Array:
	var b := PackedFloat32Array()
	b.resize(int(seconds * RATE))
	return b


func _to_stream(buf: PackedFloat32Array, loop := false) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(buf.size() * 2)
	for k in buf.size():
		var v := clampf(buf[k], -1.0, 1.0)
		bytes.encode_s16(k * 2, int(v * 32000.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.stereo = false
	s.data = bytes
	if loop:
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		s.loop_end = buf.size()
	return s


func _build_all() -> void:
	var b: PackedFloat32Array

	b = _make(0.07); _tone(b, 0, 0.06, 1100, 600, "tri", 0.45); _streams["click"] = _to_stream(b)
	b = _make(0.05); _tone(b, 0, 0.04, 1500, 1700, "sine", 0.18); _streams["hover"] = _to_stream(b)
	b = _make(0.3)
	_tone(b, 0, 0.28, 150, 140, "saw", 0.22); _tone(b, 0, 0.28, 155, 146, "square", 0.12)
	_streams["error"] = _to_stream(b)
	b = _make(0.9)
	var notes := [1046.5, 1318.5, 1568.0, 2093.0]
	for k in notes.size():
		_tone(b, k * 0.07, 0.6, notes[k], notes[k], "sine", 0.28, 0.004)
		_tone(b, k * 0.07, 0.4, notes[k] * 2.0, notes[k] * 2.0, "sine", 0.06, 0.004)
	_streams["chime"] = _to_stream(b)
	b = _make(0.12); _tone(b, 0, 0.11, 660, 680, "sine", 0.45); _tone(b, 0, 0.06, 1320, 1320, "tri", 0.1); _streams["blip"] = _to_stream(b)
	b = _make(0.16); _noise(b, 0, 0.14, 0.55, 0.95, 0.6); _tone(b, 0, 0.05, 3000, 1800, "square", 0.08); _streams["spark"] = _to_stream(b)
	b = _make(0.14); _tone(b, 0, 0.1, 190, 80, "sine", 0.7); _noise(b, 0, 0.03, 0.4, 0.9, 0.9); _tone(b, 0, 0.03, 2400, 2400, "square", 0.08); _streams["connect"] = _to_stream(b)
	b = _make(0.32); _noise(b, 0, 0.3, 0.5, 0.05, 0.5, 0.08); _streams["swipe"] = _to_stream(b)
	b = _make(0.24); _tone(b, 0, 0.09, 880, 880, "square", 0.16); _tone(b, 0.11, 0.12, 1320, 1320, "square", 0.16); _streams["beep_ok"] = _to_stream(b)
	b = _make(0.25); _tone(b, 0, 0.24, 240, 200, "square", 0.2); _streams["beep_bad"] = _to_stream(b)
	b = _make(0.16); _tone(b, 0, 0.15, 110, 260, "sine", 0.55, 0.01, 0.5); _streams["glug"] = _to_stream(b)
	b = _make(0.6); _noise(b, 0, 0.55, 0.6, 0.7, 0.08); _tone(b, 0, 0.2, 300, 120, "sine", 0.3); _streams["splash"] = _to_stream(b)
	b = _make(0.7); _noise(b, 0, 0.65, 0.8, 0.04, 0.02, 0.05); _tone(b, 0, 0.6, 55, 45, "sine", 0.4, 0.05); _streams["rumble"] = _to_stream(b)
	b = _make(0.12); _tone(b, 0, 0.09, 520, 90, "sine", 0.7); _noise(b, 0, 0.05, 0.35, 0.8, 0.3); _streams["pop"] = _to_stream(b)
	b = _make(0.45); _noise(b, 0, 0.42, 0.5, 0.02, 0.6, 0.2); _streams["whoosh"] = _to_stream(b)
	b = _make(0.18); _tone(b, 0, 0.15, 95, 70, "square", 0.35); _noise(b, 0, 0.05, 0.5, 0.5, 0.2); _streams["clunk"] = _to_stream(b)
	b = _make(0.35); _tone(b, 0, 0.32, 1568, 1568, "sine", 0.35, 0.002); _tone(b, 0, 0.2, 3136, 3136, "sine", 0.08); _streams["ping"] = _to_stream(b)
	b = _make(0.22); _noise(b, 0, 0.08, 0.8, 0.6, 0.1); _tone(b, 0, 0.18, 120, 50, "sine", 0.7); _streams["stamp"] = _to_stream(b)
	b = _make(0.45); _noise(b, 0, 0.1, 0.7, 0.95, 0.4); _tone(b, 0.04, 0.4, 160, 40, "saw", 0.45); _streams["kill"] = _to_stream(b)
	b = _make(1.3)
	for k in 4:
		_tone(b, k * 0.3, 0.28, 620 if k % 2 == 0 else 820, 640 if k % 2 == 0 else 840, "square", 0.18, 0.01)
	_streams["alarm"] = _to_stream(b)
	b = _make(1.0); _tone(b, 0, 0.9, 233, 220, "saw", 0.2, 0.002); _tone(b, 0, 0.9, 247, 236, "saw", 0.2, 0.002); _tone(b, 0, 0.5, 466, 440, "square", 0.08); _streams["body"] = _to_stream(b)
	b = _make(0.25); _tone(b, 0, 0.1, 400, 120, "sine", 0.6); _tone(b, 0.05, 0.18, 1800, 1700, "square", 0.07); _noise(b, 0, 0.08, 0.4, 0.7, 0.3); _streams["vent"] = _to_stream(b)
	b = _make(0.03); _noise(b, 0, 0.02, 0.35, 0.9, 0.9); _streams["type"] = _to_stream(b)
	b = _make(0.15); _tone(b, 0, 0.13, 740, 990, "tri", 0.4); _streams["vote"] = _to_stream(b)
	b = _make(1.4); _noise(b, 0, 1.35, 0.6, 0.01, 0.4, 0.5); _tone(b, 0, 1.3, 300, 60, "sine", 0.25, 0.3); _streams["eject"] = _to_stream(b)
	b = _make(0.35); _noise(b, 0, 0.12, 0.8, 0.5, 0.1); _tone(b, 0, 0.3, 80, 50, "square", 0.4); _streams["door"] = _to_stream(b)
	b = _make(0.03); _tone(b, 0, 0.02, 2000, 2000, "square", 0.12); _streams["tick"] = _to_stream(b)
	b = _make(1.0)
	_tone(b, 0, 0.5, 520, 900, "saw", 0.16, 0.02); _tone(b, 0.5, 0.5, 900, 520, "saw", 0.16, 0.02)
	_streams["siren"] = _to_stream(b, true)
	b = _make(1.6); _tone(b, 0, 1.5, 110, 110, "saw", 0.18, 0.1); _tone(b, 0, 1.5, 164.8, 164.8, "saw", 0.12, 0.1); _tone(b, 0, 1.5, 55, 55, "sine", 0.4, 0.05); _streams["reveal"] = _to_stream(b)
	b = _make(1.6)
	var win := [523.25, 659.25, 783.99, 1046.5]
	for k in win.size():
		_tone(b, k * 0.15, 0.9, win[k], win[k], "tri", 0.25, 0.01)
	_streams["win"] = _to_stream(b)
	b = _make(1.6)
	var lose := [392.0, 349.2, 311.1, 261.6]
	for k in lose.size():
		_tone(b, k * 0.22, 0.8, lose[k], lose[k] * 0.98, "saw", 0.15, 0.01)
	_streams["lose"] = _to_stream(b)
	b = _make(0.5)
	for k in 5:
		_tone(b, k * 0.05, 0.25, 880 * pow(1.122, k), 880 * pow(1.122, k), "sine", 0.12)
	_streams["shimmer"] = _to_stream(b)
	b = _make(0.25); _tone(b, 0, 0.22, 300, 900, "sine", 0.3, 0.02); _streams["open"] = _to_stream(b)
	b = _make(0.25); _tone(b, 0, 0.2, 800, 250, "sine", 0.28, 0.01); _streams["close"] = _to_stream(b)
	b = _make(0.4); _tone(b, 0, 0.35, 200, 200, "sine", 0.25, 0.05); _tone(b, 0, 0.35, 300, 300, "sine", 0.15, 0.05); _streams["hum"] = _to_stream(b)

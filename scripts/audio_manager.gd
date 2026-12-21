extends Node

const SFX_PATHS := {
	"swing": "res://assets/audio/sword_swing.wav",
	"hit": "res://assets/audio/hit_flesh.wav",
	"parry": "res://assets/audio/parry_clang.wav",
	"block": "res://assets/audio/block_clang.wav",
	"step": "res://assets/audio/water_step.wav",
	"roll": "res://assets/audio/roll_splash.wav",
	"flask": "res://assets/audio/flask_drink.wav",
	"waterfowl": "res://assets/audio/waterfowl_wind.wav",
	"aeonia": "res://assets/audio/scarlet_aeonia.wav",
	"boss_death": "res://assets/audio/boss_death.wav",
}

var _streams: Dictionary = {}
var _pool: Array[AudioStreamPlayer] = []
var _pool_idx: int = 0
var _ambient_player: AudioStreamPlayer

func _ready() -> void:
	for i in range(12):
		var p := AudioStreamPlayer.new()
		p.bus = "Master"
		add_child(p)
		_pool.append(p)

	for key in SFX_PATHS.keys():
		var path: String = SFX_PATHS[key]
		if ResourceLoader.exists(path):
			_streams[key] = load(path)

	_ambient_player = AudioStreamPlayer.new()
	_ambient_player.volume_db = -10.0
	add_child(_ambient_player)
	var amb_path := "res://assets/audio/ambient_haligtree.wav"
	if ResourceLoader.exists(amb_path):
		var st = load(amb_path)
		if st is AudioStreamWAV:
			st.loop_mode = AudioStreamWAV.LOOP_FORWARD
			st.loop_end = int(st.get_length() * st.mix_rate)
		_ambient_player.stream = st
		_ambient_player.play()

func play_sfx(key: String, volume_db: float = -3.0, pitch_jitter: float = 0.08) -> void:
	if not _streams.has(key):
		return
	var p := _pool[_pool_idx]
	_pool_idx = (_pool_idx + 1) % _pool.size()
	p.stream = _streams[key]
	p.volume_db = volume_db
	p.pitch_scale = randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter)
	p.play()

func set_phase2_ambient(is_phase2: bool) -> void:
	if _ambient_player:
		_ambient_player.pitch_scale = 0.88 if is_phase2 else 1.0
		_ambient_player.volume_db = -7.0 if is_phase2 else -10.0

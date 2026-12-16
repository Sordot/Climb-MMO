class_name CombatAudioManager
extends Node
## Client-only procedural retro SFX player (Slice 0.5.5).
## Completely disabled on --headless servers. Uses a pooled AudioStreamPlayer bank
## with slight pitch randomization (0.92-1.08), 40 ms anti-clipping throttle,
## remote-peer -5 dB attenuation, and 600 px off-screen culling for clean 3-player dungeon mixes.

const POOL_SIZE: int = 12
const MIN_RETRIGGER_SEC: float = 0.04
const MAX_AUDIBLE_DIST_PX: float = 600.0
const REMOTE_ATTENUATION_DB: float = -5.0
const BASE_VOLUME_DB: float = -6.0

const SFX_PATHS: Dictionary = {
	"sword_swing": "res://assets/audio/sfx/sword_swing.wav",
	"sword_hit": "res://assets/audio/sfx/sword_hit.wav",
	"shield_clang": "res://assets/audio/sfx/shield_clang.wav",
	"heavy_stagger": "res://assets/audio/sfx/heavy_stagger.wav",
	"arcane_zap": "res://assets/audio/sfx/arcane_zap.wav",
	"blink_whoosh": "res://assets/audio/sfx/blink_whoosh.wav",
	"pyroclasm_boom": "res://assets/audio/sfx/pyroclasm_boom.wav",
	"frost_crackle": "res://assets/audio/sfx/frost_crackle.wav",
	"monk_palm": "res://assets/audio/sfx/monk_palm.wav",
	"barrier_chime": "res://assets/audio/sfx/barrier_chime.wav",
	"heal_chime": "res://assets/audio/sfx/heal_chime.wav",
	"dodge_whoosh": "res://assets/audio/sfx/dodge_whoosh.wav",
	"enemy_telegraph": "res://assets/audio/sfx/enemy_telegraph.wav",
	"boss_roar": "res://assets/audio/sfx/boss_roar.wav",
	"taunt_shout": "res://assets/audio/sfx/taunt_shout.wav",
	"stealth_vanish": "res://assets/audio/sfx/stealth_vanish.wav",
	"trap_place": "res://assets/audio/sfx/trap_place.wav",
	"trap_snap": "res://assets/audio/sfx/trap_snap.wav",
	"curse_cast": "res://assets/audio/sfx/curse_cast.wav",
	"bow_shot": "res://assets/audio/sfx/bow_shot.wav",
}

var muted: bool = false
var _disabled: bool = false
var _players: Array[AudioStreamPlayer] = []
var _next_player_idx: int = 0
## sfx_id -> AudioStream
var _streams: Dictionary = {}
## sfx_id -> last_play_msec
var _last_play_msec: Dictionary = {}


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		_disabled = true
		return

	for i: int in range(POOL_SIZE):
		var player: AudioStreamPlayer = AudioStreamPlayer.new()
		player.name = "SfxPlayer_%d" % i
		add_child(player)
		_players.append(player)

	for sfx_key_val: Variant in SFX_PATHS.keys():
		var sfx_id: String = str(sfx_key_val)
		var res_path: String = str(SFX_PATHS[sfx_id])
		var stream: AudioStream = null
		if ResourceLoader.exists(res_path):
			var loaded: Resource = load(res_path)
			if loaded is AudioStream:
				stream = loaded as AudioStream
		if stream == null:
			var abs_path: String = ProjectSettings.globalize_path(res_path)
			if FileAccess.file_exists(abs_path):
				stream = AudioStreamWAV.load_from_file(abs_path)
		if stream != null:
			_streams[sfx_id] = stream


func set_muted(is_muted: bool) -> void:
	muted = is_muted
	if muted:
		for p: AudioStreamPlayer in _players:
			if is_instance_valid(p) and p.playing:
				p.stop()


func is_muted() -> bool:
	return muted


func play_sfx(
	sfx_id: String,
	world_pos: Vector2,
	listener_pos: Vector2,
	is_local_actor: bool = true,
	volume_offset_db: float = 0.0,
	ignore_distance: bool = false
) -> void:
	if _disabled or muted or _players.is_empty():
		return
	if not _streams.has(sfx_id):
		return

	var dist: float = listener_pos.distance_to(world_pos)
	if not ignore_distance and dist > MAX_AUDIBLE_DIST_PX:
		return

	var now_msec: int = Time.get_ticks_msec()
	var prev_msec: int = int(_last_play_msec.get(sfx_id, -9999))
	if float(now_msec - prev_msec) * 0.001 < MIN_RETRIGGER_SEC:
		return
	_last_play_msec[sfx_id] = now_msec

	var db: float = BASE_VOLUME_DB + volume_offset_db
	if not is_local_actor:
		db += REMOTE_ATTENUATION_DB
	if not ignore_distance and dist > 220.0:
		var falloff_t: float = clampf((dist - 220.0) / (MAX_AUDIBLE_DIST_PX - 220.0), 0.0, 1.0)
		db -= 3.5 * falloff_t

	var player: AudioStreamPlayer = _players[_next_player_idx]
	_next_player_idx = (_next_player_idx + 1) % _players.size()
	player.stream = _streams[sfx_id] as AudioStream
	player.volume_db = db
	player.pitch_scale = randf_range(0.92, 1.08)
	player.play()

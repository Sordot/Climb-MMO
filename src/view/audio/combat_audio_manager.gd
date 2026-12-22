class_name CombatAudioManager
extends Node
## Client-only unified Combat, Movement & Ambient Audio Manager (Slice 0.5.5 -> 0.6b).
## Completely disabled on --headless servers. Supports Master / SFX / Ambience volume sliders
## and individual Mute toggles persisted locally to user://client_settings.cfg, while ensuring
## --bot instances force-mute at runtime without overwriting saved preferences.

const SETTINGS_PATH: String = "user://client_settings.cfg"
const POOL_SIZE: int = 16
const MIN_RETRIGGER_SEC: float = 0.04
const MAX_CONCURRENT_SAME_SFX: int = 2
const MAX_AUDIBLE_DIST_PX: float = 600.0
const MAX_REMOTE_MOVE_DIST_PX: float = 450.0
const REMOTE_ATTENUATION_DB: float = -5.0
const REMOTE_MOVE_ATTENUATION_DB: float = -8.0
const BASE_SFX_DB: float = -5.0
const BASE_AMBIENCE_DB: float = -12.0
## Looping cavern ambience temporarily disabled (flip true to re-enable crossfaded ambient beds).
const ENABLE_AMBIENCE_LOOPS: bool = false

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
	"nunchuck_swing": "res://assets/audio/sfx/nunchuck_swing.wav",
	"barrier_chime": "res://assets/audio/sfx/barrier_chime.wav",
	"heal_chime": "res://assets/audio/sfx/heal_chime.wav",
	"dodge_whoosh": "res://assets/audio/sfx/dodge_whoosh.wav",
	"enemy_telegraph": "res://assets/audio/sfx/enemy_telegraph.wav",
	"boar_snort": "res://assets/audio/sfx/boar_snort.wav",
	"spider_hiss": "res://assets/audio/sfx/spider_hiss.wav",
	"bat_screech": "res://assets/audio/sfx/bat_screech.wav",
	"scorpion_chitter": "res://assets/audio/sfx/scorpion_chitter.wav",
	"viper_hiss": "res://assets/audio/sfx/viper_hiss.wav",
	"beetle_hiss": "res://assets/audio/sfx/beetle_hiss.wav",
	"golem_slam": "res://assets/audio/sfx/golem_slam.wav",
	"boss_roar": "res://assets/audio/sfx/boss_roar.wav",
	"taunt_shout": "res://assets/audio/sfx/taunt_shout.wav",
	"stealth_vanish": "res://assets/audio/sfx/stealth_vanish.wav",
	"trap_place": "res://assets/audio/sfx/trap_place.wav",
	"trap_snap": "res://assets/audio/sfx/trap_snap.wav",
	"curse_cast": "res://assets/audio/sfx/curse_cast.wav",
	"bow_shot": "res://assets/audio/sfx/bow_shot.wav",
	"arrow_hit": "res://assets/audio/sfx/arrow_hit.wav",
	"pyro_cast": "res://assets/audio/sfx/pyro_cast.wav",
	"spirit_cast": "res://assets/audio/sfx/spirit_cast.wav",
	"arcane_impact": "res://assets/audio/sfx/arcane_impact.wav",
	"footstep_stone": "res://assets/audio/sfx/footstep_stone.wav",
	"jump_whoosh": "res://assets/audio/sfx/jump_whoosh.wav",
	"land_thud": "res://assets/audio/sfx/land_thud.wav",
	"ladder_tap": "res://assets/audio/sfx/ladder_tap.wav",
	"mantle_scuff": "res://assets/audio/sfx/mantle_scuff.wav",
	"portal_chime": "res://assets/audio/sfx/portal_chime.wav",
	"gather_mine": "res://assets/audio/sfx/gather_mine.wav",
	"gather_herb": "res://assets/audio/sfx/gather_herb.wav",
	"gather_chop": "res://assets/audio/sfx/gather_chop.wav",
	"gather_skin": "res://assets/audio/sfx/gather_skin.wav",
	"craft_anvil_tap": "res://assets/audio/sfx/craft_anvil_tap.wav",
	"craft_sizzle": "res://assets/audio/sfx/craft_sizzle.wav",
	"craft_bubble": "res://assets/audio/sfx/craft_bubble.wav",
	"craft_work": "res://assets/audio/sfx/craft_work.wav",
	"footstep_moss": "res://assets/audio/sfx/footstep_moss.wav",
	"enemy_dissolve": "res://assets/audio/sfx/enemy_dissolve.wav",
	"boss_shatter": "res://assets/audio/sfx/boss_shatter.wav",
	"ui_equip": "res://assets/audio/sfx/ui_equip.wav",
	"ui_coin": "res://assets/audio/sfx/ui_coin.wav",
	"ui_anvil": "res://assets/audio/sfx/ui_anvil.wav",
	"ui_potion": "res://assets/audio/sfx/ui_potion.wav",
	"ui_talent": "res://assets/audio/sfx/ui_talent.wav",
	"ui_loot_common": "res://assets/audio/sfx/ui_loot_common.wav",
	"ui_loot_epic": "res://assets/audio/sfx/ui_loot_epic.wav",
	"ui_quest_accept": "res://assets/audio/sfx/ui_quest_accept.wav",
	"ui_quest_complete": "res://assets/audio/sfx/ui_quest_complete.wav",
	"fish_bite_chime": "res://assets/audio/sfx/fish_bite_chime.wav",
	"water_splash": "res://assets/audio/sfx/water_splash.wav",
	"fish_catch": "res://assets/audio/sfx/fish_catch.wav",
	"bomb_pop": "res://assets/audio/sfx/bomb_pop.wav",
}

const AMBIENCE_PATHS: Dictionary = {
	"sanctuary": "res://assets/audio/ambient/cavern_sanctuary_loop.wav",
	"depths": "res://assets/audio/ambient/cavern_depths_loop.wav",
}

var master_volume: float = 0.85
var sfx_volume: float = 0.85
var movement_volume: float = 1.0
var ambience_volume: float = 0.65
var master_muted: bool = false
var sfx_muted: bool = false
var movement_muted: bool = false
var ambience_muted: bool = false
## Runtime-only force-mute for --bot clients (never overwrites user://client_settings.cfg).
var bot_force_muted: bool = false

var _disabled: bool = false
var _players: Array[AudioStreamPlayer] = []
var _next_player_idx: int = 0
## sfx_id -> AudioStream
var _streams: Dictionary = {}
## ambience_id -> AudioStreamWAV (configured with LOOP_FORWARD)
var _ambience_streams: Dictionary = {}
## sfx_id -> last_play_msec
var _last_play_msec: Dictionary = {}

# Dual-channel ambience crossfader
var _amb_players: Array[AudioStreamPlayer] = []
var _amb_weights: Array[float] = [0.0, 0.0]
var _amb_active_slot: int = 0
var _current_ambience_id: String = ""
var _crossfade_rate: float = 1.25


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		_disabled = true
		set_process(false)
		return

	load_settings()

	for i: int in range(POOL_SIZE):
		var player: AudioStreamPlayer = AudioStreamPlayer.new()
		player.name = "SfxPlayer_%d" % i
		add_child(player)
		_players.append(player)

	for slot: int in range(2):
		var amb: AudioStreamPlayer = AudioStreamPlayer.new()
		amb.name = "AmbiencePlayer_%d" % slot
		amb.volume_db = -80.0
		add_child(amb)
		_amb_players.append(amb)

	for sfx_key_val: Variant in SFX_PATHS.keys():
		var sfx_id: String = str(sfx_key_val)
		var stream: AudioStream = _load_wav_stream(str(SFX_PATHS[sfx_id]), false)
		if stream != null:
			_streams[sfx_id] = stream

	for amb_key_val: Variant in AMBIENCE_PATHS.keys():
		var amb_id: String = str(amb_key_val)
		var stream: AudioStream = _load_wav_stream(str(AMBIENCE_PATHS[amb_id]), true)
		if stream != null:
			_ambience_streams[amb_id] = stream


func _load_wav_stream(res_path: String, enable_loop: bool) -> AudioStream:
	var stream: AudioStream = null
	if ResourceLoader.exists(res_path):
		var loaded: Resource = load(res_path)
		if loaded is AudioStream:
			stream = loaded as AudioStream
	if stream == null:
		var abs_path: String = ProjectSettings.globalize_path(res_path)
		if FileAccess.file_exists(abs_path):
			stream = AudioStreamWAV.load_from_file(abs_path)

	# Guardrail: Explicitly configure LOOP_FORWARD with valid loop_begin/loop_end on ambient WAVs.
	if enable_loop and stream is AudioStreamWAV:
		var wav: AudioStreamWAV = (stream as AudioStreamWAV).duplicate() as AudioStreamWAV
		var bytes_per_sample: int = 2 if wav.format == AudioStreamWAV.FORMAT_16_BITS else 1
		var channels: int = 2 if wav.stereo else 1
		var frame_bytes: int = maxi(1, bytes_per_sample * channels)
		var sample_count: int = int(wav.data.size() / frame_bytes)
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = maxi(1, sample_count)
		return wav
	return stream


func load_settings() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return
	master_volume = clampf(float(cfg.get_value("audio", "master_volume", 0.85)), 0.0, 1.0)
	sfx_volume = clampf(float(cfg.get_value("audio", "sfx_volume", 0.85)), 0.0, 1.0)
	movement_volume = clampf(float(cfg.get_value("audio", "movement_volume", 1.0)), 0.0, 1.0)
	ambience_volume = clampf(float(cfg.get_value("audio", "ambience_volume", 0.65)), 0.0, 1.0)
	master_muted = bool(cfg.get_value("audio", "master_muted", false))
	sfx_muted = bool(cfg.get_value("audio", "sfx_muted", false))
	movement_muted = bool(cfg.get_value("audio", "movement_muted", false))
	ambience_muted = bool(cfg.get_value("audio", "ambience_muted", false))


func save_settings() -> void:
	if _disabled or bot_force_muted:
		return
	var cfg: ConfigFile = ConfigFile.new()
	cfg.set_value("audio", "master_volume", master_volume)
	cfg.set_value("audio", "sfx_volume", sfx_volume)
	cfg.set_value("audio", "movement_volume", movement_volume)
	cfg.set_value("audio", "ambience_volume", ambience_volume)
	cfg.set_value("audio", "master_muted", master_muted)
	cfg.set_value("audio", "sfx_muted", sfx_muted)
	cfg.set_value("audio", "movement_muted", movement_muted)
	cfg.set_value("audio", "ambience_muted", ambience_muted)
	cfg.save(SETTINGS_PATH)


func set_bot_force_muted(is_bot_muted: bool) -> void:
	bot_force_muted = is_bot_muted
	_apply_live_mixer()


func set_master_volume(val: float, persist: bool = true) -> void:
	master_volume = clampf(val, 0.0, 1.0)
	_apply_live_mixer()
	if persist:
		save_settings()


func set_sfx_volume(val: float, persist: bool = true) -> void:
	sfx_volume = clampf(val, 0.0, 1.0)
	_apply_live_mixer()
	if persist:
		save_settings()


func set_movement_volume(val: float, persist: bool = true) -> void:
	movement_volume = clampf(val, 0.0, 1.0)
	if persist:
		save_settings()


func set_movement_muted(is_muted: bool, persist: bool = true) -> void:
	movement_muted = is_muted
	if persist:
		save_settings()


func play_preview_sfx(sfx_id: String = "gather_mine") -> void:
	play_sfx(sfx_id, Vector2.ZERO, Vector2.ZERO, true, -2.0, true)


func set_ambience_volume(val: float, persist: bool = true) -> void:
	ambience_volume = clampf(val, 0.0, 1.0)
	_apply_live_mixer()
	if persist:
		save_settings()


func set_master_muted(is_muted: bool, persist: bool = true) -> void:
	master_muted = is_muted
	_apply_live_mixer()
	if persist:
		save_settings()


func set_sfx_muted(is_muted: bool, persist: bool = true) -> void:
	sfx_muted = is_muted
	_apply_live_mixer()
	if persist:
		save_settings()


func set_ambience_muted(is_muted: bool, persist: bool = true) -> void:
	ambience_muted = is_muted
	_apply_live_mixer()
	if persist:
		save_settings()


func export_audio_settings() -> Dictionary:
	return {
		"master_volume": master_volume,
		"sfx_volume": sfx_volume,
		"movement_volume": movement_volume,
		"ambience_volume": ambience_volume,
		"master_muted": master_muted,
		"sfx_muted": sfx_muted,
		"movement_muted": movement_muted,
		"ambience_muted": ambience_muted,
		"bot_force_muted": bot_force_muted,
	}


func set_ambience(ambience_id: String, crossfade_sec: float = 0.8) -> void:
	if not ENABLE_AMBIENCE_LOOPS:
		stop_ambience()
		return
	if _disabled or _amb_players.size() < 2:
		return
	if ambience_id == _current_ambience_id and _amb_players[_amb_active_slot].playing:
		return
	if not _ambience_streams.has(ambience_id):
		return

	_current_ambience_id = ambience_id
	_crossfade_rate = 1.0 / maxf(0.1, crossfade_sec)
	_amb_active_slot = 1 - _amb_active_slot
	var next_player: AudioStreamPlayer = _amb_players[_amb_active_slot]
	next_player.stream = _ambience_streams[ambience_id] as AudioStream
	_amb_weights[_amb_active_slot] = 0.01
	next_player.volume_db = -80.0
	if not next_player.playing:
		next_player.play()
	_apply_live_mixer()


func stop_ambience() -> void:
	_current_ambience_id = ""
	for i: int in range(_amb_players.size()):
		_amb_weights[i] = 0.0
		if is_instance_valid(_amb_players[i]) and _amb_players[i].playing:
			_amb_players[i].stop()


func _process(delta: float) -> void:
	if _disabled or _amb_players.size() < 2 or _current_ambience_id.is_empty():
		return
	var changed: bool = false
	for i: int in range(2):
		var target: float = 1.0 if i == _amb_active_slot else 0.0
		if not is_equal_approx(_amb_weights[i], target):
			_amb_weights[i] = move_toward(_amb_weights[i], target, _crossfade_rate * delta)
			changed = true
			if _amb_weights[i] <= 0.001 and _amb_players[i].playing and i != _amb_active_slot:
				_amb_players[i].stop()
	if changed:
		_apply_live_mixer()


func _apply_live_mixer() -> void:
	if _disabled:
		return
	var eff_sfx_lin: float = _get_effective_sfx_linear()
	if eff_sfx_lin <= 0.0001:
		for p: AudioStreamPlayer in _players:
			if is_instance_valid(p) and p.playing:
				p.stop()

	var eff_amb_lin: float = _get_effective_ambience_linear()
	for i: int in range(_amb_players.size()):
		var ap: AudioStreamPlayer = _amb_players[i]
		if not is_instance_valid(ap):
			continue
		var gain: float = eff_amb_lin * _amb_weights[i]
		if gain <= 0.0005:
			ap.volume_db = -80.0
		else:
			ap.volume_db = BASE_AMBIENCE_DB + linear_to_db(gain)


func _get_effective_sfx_linear() -> float:
	if bot_force_muted or master_muted or sfx_muted:
		return 0.0
	return clampf(master_volume * sfx_volume, 0.0, 1.0)


func _get_effective_ambience_linear() -> float:
	if bot_force_muted or master_muted or ambience_muted:
		return 0.0
	return clampf(master_volume * ambience_volume, 0.0, 1.0)


func play_sfx(
	sfx_id: String,
	world_pos: Vector2,
	listener_pos: Vector2,
	is_local_actor: bool = true,
	volume_offset_db: float = 0.0,
	ignore_distance: bool = false
) -> void:
	if _disabled or _players.is_empty():
		return
	var eff_lin: float = _get_effective_sfx_linear()
	if eff_lin <= 0.0005:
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

	# Polyphony cap per SFX so heavy AoE pulls never stack and clip.
	var target_stream: AudioStream = _streams[sfx_id] as AudioStream
	var playing_same: int = 0
	for p: AudioStreamPlayer in _players:
		if p.playing and p.stream == target_stream:
			playing_same += 1
			if playing_same >= MAX_CONCURRENT_SAME_SFX:
				return
	_last_play_msec[sfx_id] = now_msec

	var db: float = BASE_SFX_DB + linear_to_db(eff_lin) + volume_offset_db
	if not is_local_actor:
		db += REMOTE_ATTENUATION_DB
	if not ignore_distance and dist > 220.0:
		var falloff_t: float = clampf((dist - 220.0) / (MAX_AUDIBLE_DIST_PX - 220.0), 0.0, 1.0)
		db -= 3.5 * falloff_t

	var player: AudioStreamPlayer = _players[_next_player_idx]
	_next_player_idx = (_next_player_idx + 1) % _players.size()
	player.stream = target_stream
	player.volume_db = db
	player.pitch_scale = randf_range(0.92, 1.08)
	player.play()


## Non-spatial UI foley routed cleanly through Master * SFX sliders (muted on --bot & --headless).
func play_ui_sfx(sfx_id: String, volume_offset_db: float = -1.5, pitch_jitter: float = 0.04) -> void:
	if _disabled or _players.is_empty():
		return
	var eff_lin: float = _get_effective_sfx_linear()
	if eff_lin <= 0.0005 or not _streams.has(sfx_id):
		return
	var now_msec: int = Time.get_ticks_msec()
	var prev_msec: int = int(_last_play_msec.get(sfx_id, -9999))
	if float(now_msec - prev_msec) * 0.001 < 0.055:
		return
	_last_play_msec[sfx_id] = now_msec
	var player: AudioStreamPlayer = _players[_next_player_idx]
	_next_player_idx = (_next_player_idx + 1) % _players.size()
	player.stream = _streams[sfx_id] as AudioStream
	player.volume_db = BASE_SFX_DB + linear_to_db(eff_lin) + volume_offset_db
	player.pitch_scale = randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter)
	player.play()


## Attenuated movement SFX helper (remote footsteps -8 dB & culled > 450 px for clean 3-player mixes).
func play_movement_sfx(
	sfx_id: String,
	world_pos: Vector2,
	listener_pos: Vector2,
	is_local_actor: bool = true,
	volume_offset_db: float = 0.0
) -> void:
	var is_gathering: bool = (sfx_id == "gather_mine" or sfx_id == "gather_herb")
	if not is_gathering:
		if movement_muted or movement_volume <= 0.0005:
			return
		volume_offset_db += linear_to_db(movement_volume)
	if not is_local_actor and listener_pos.distance_to(world_pos) > MAX_REMOTE_MOVE_DIST_PX:
		return
	var extra_db: float = volume_offset_db + (0.0 if is_local_actor else (REMOTE_MOVE_ATTENUATION_DB - REMOTE_ATTENUATION_DB))
	play_sfx(sfx_id, world_pos, listener_pos, is_local_actor, extra_db, is_local_actor)

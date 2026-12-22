class_name ClientWorldController
extends Node
## Client-only world renderer, local input prediction, server reconciliation replay,
## remote peer/enemy/projectile interpolation, corpse marker, and combat VFX layer.

signal vendor_range_exited()
signal bank_range_exited()
signal npc_dialogue_range_exited()
signal boss_slain(boss_name: String)
signal nearby_stations_changed(station_ids: PackedStringArray)
signal item_targeting_changed(active: bool, item_id: String)
signal targeted_item_confirmed(item_id: String, target_pos: Vector2)
signal targeted_item_rejected(reason: String)

const PLAYER_SCENE: PackedScene = preload("res://scenes/entities/player/player.tscn")
const REMOTE_PROXY_SCENE: PackedScene = preload("res://scenes/entities/player/remote_player_proxy.tscn")
const ENEMY_PROXY_SCENE: PackedScene = preload("res://scenes/entities/enemies/enemy_proxy.tscn")
const FLOOR_CONFIG_PATHS: Array[String] = [
	"res://data/floors/floor_01_config.tres",
	"res://data/floors/floor_02_config.tres",
	"res://data/floors/floor_03_config.tres",
	"res://data/floors/floor_04_config.tres",
	"res://data/floors/dungeon_sunken_den_config.tres",
]

const MAX_PENDING_INPUTS: int = 120
const REDUNDANT_INPUT_SEND_COUNT: int = 3
const RECONCILE_POS_TOLERANCE: float = 4.0
const VENDOR_AUTO_CLOSE_RADIUS: float = 96.0
const BANK_AUTO_CLOSE_RADIUS: float = 96.0
const PEER_INTERACT_RADIUS: float = 96.0
const NAMEPLATE_FADE_OUT_DIST: float = 145.0
const NAMEPLATE_FULL_DIST: float = 110.0
const ENEMY_NAMEPLATE_FADE_OUT_DIST: float = 360.0
const ENEMY_NAMEPLATE_FULL_DIST: float = 300.0
const NAMEPLATE_OVERLAP_DX: float = 104.0
const NAMEPLATE_OVERLAP_DY: float = 44.0
const CHATTER_FOCUS_SUPPRESS_DX: float = 130.0
const CHATTER_FOCUS_SUPPRESS_DY: float = 64.0
const PEER_NPC_OVERLAP_DX: float = 44.0
const PEER_NPC_OVERLAP_DY: float = 40.0
const SKILL_BUFFER_WINDOW_SEC: float = 0.14
const SKILL_BUFFER_LEAD_SEC: float = 0.025
const SKINNABLE_CORPSE_POOL_SIZE: int = 16
const WORLD_GADGET_POOL_SIZE: int = 12

var _floor_configs: Dictionary = {}
var _floor_scenes: Dictionary = {}

var _current_floor_id: String = ""
var _current_layer_id: String = "hub"
var _current_floor: FloorBase = null
var _atmosphere_layer: FloorAtmosphereLayer = null
var _current_atmosphere: FloorAtmosphereConfig = null
var _local_player: PlayerController = null
var _local_visuals: PlayerVisuals = null
var _camera: FollowCamera = null
var _vfx_layer: CombatVfxLayer = null
var _corpse_marker: CorpseMarker = null
var _has_loaded_initial_floor: bool = false
var _local_step_timer: float = 0.0
var _local_ladder_timer: float = 0.0
var _local_gather_timer: float = 0.0
var _last_local_activity_kind: int = 0
var _cached_tool_tiers: Dictionary = {"mining": -1, "logging": -1, "botany": -1, "skinning": -1, "fishing": -1}
var _was_local_stealthed: bool = false
var _afterimage_remaining: int = 0
var _afterimage_timer: float = 0.0
var _afterimage_tint: Color = Color(0.55, 0.88, 1.0, 0.56)
var _dungeon_state_initialized: bool = false
var _boss_was_defeated: bool = false
var _last_boss_pos: Vector2 = Vector2.ZERO
var _suppress_dissolve_ticks: int = 0

var _is_ghost: bool = false
var _corpse_floor_id: String = ""
var _corpse_pos: Vector2 = Vector2.ZERO
var _was_near_vendor: bool = false
var _was_near_bank: bool = false
var _was_near_any_npc: bool = false
var _active_chatter_npc: Node2D = null
var _cached_npc_markers: Dictionary = {}
var _personal_node_cooldowns: Dictionary = {}
var _personal_cache_cooldowns: Dictionary = {}
var _discovered_landmarks: Dictionary = {}
var _ui_panel_blocks_skills: bool = false
var _text_input_focused: bool = false
var _map_overlay_open: bool = false
var _bot_enabled: bool = false
var _bot_pilot: DevBotPilot = DevBotPilot.new()
var _last_local_snap: PlayerSnapshot = null
var _cached_local_level: int = 1
var _local_peer_id: int = 0
var _audio_manager: CombatAudioManager = null

# Client-side 140 ms skill input buffer (cleared immediately on defensive cancels, Ghost, or UI panels).
var _buffered_skill_slot: int = -1
var _buffered_skill_timer: float = 0.0
var _buffered_aim_dir: Vector2 = Vector2.RIGHT

## peer_id -> RemotePlayerProxy
var _remote_proxies: Dictionary = {}
## mob_uid -> EnemyProxy
var _enemy_proxies: Dictionary = {}
## proj_uid -> ProjectileProxy
var _projectile_proxies: Dictionary = {}
## trap_uid -> TrapProxy
var _trap_proxies: Dictionary = {}
## Pre-pooled client SkinnableCorpseProxy instances (zero queue_free churn).
var _skinnable_corpse_pool: Array[SkinnableCorpseProxy] = []
var _world_gadget_pool: Array[WorldGadgetProxy] = []
var _fishing_overlay: FishingLineOverlay = null
var _targeting_overlay: TargetingReticleOverlay = null
var _targeting_active: bool = false
var _targeting_item_id: String = ""
var _targeting_mode: int = int(ItemConfig.TargetingMode.INSTANT_SELF)
var _targeting_range_px: float = 260.0
var _targeting_effect_radius_px: float = 84.0
var _targeting_accent_col: Color = Color.WHITE
var _targeting_last_result: Dictionary = {}
var _suppress_lmb_until_release: bool = false
var _suppress_rmb_until_release: bool = false
var _is_current_floor_dungeon: bool = false
var _current_arena_sealed: bool = false
var _cached_skinning_level: int = 1
var _cached_nearby_stations: PackedStringArray = PackedStringArray()
var _party_member_ids: Array[int] = []
var _pending_movement_config: MovementConfig = null

var _next_input_seq: int = 1
var _last_displacement_epoch: int = -1
var _pending_inputs: Array[PlayerInputFrame] = []
var _predicted_positions: Dictionary = {}


func _ready() -> void:
	for path: String in FLOOR_CONFIG_PATHS:
		var res: Resource = load(path)
		if res is FloorConfig:
			var cfg: FloorConfig = res as FloorConfig
			_floor_configs[cfg.floor_id] = cfg
			var scene: Resource = load(cfg.scene_path)
			if scene is PackedScene:
				_floor_scenes[cfg.floor_id] = scene as PackedScene


func clear_world() -> void:
	_pending_inputs.clear()
	_predicted_positions.clear()
	_remote_proxies.clear()
	_enemy_proxies.clear()
	_projectile_proxies.clear()
	_trap_proxies.clear()
	_skinnable_corpse_pool.clear()
	_world_gadget_pool.clear()
	if is_instance_valid(_fishing_overlay):
		_fishing_overlay.clear_all()
	_fishing_overlay = null
	if _targeting_active:
		cancel_item_targeting()
	_targeting_overlay = null
	_suppress_lmb_until_release = false
	_suppress_rmb_until_release = false
	_is_current_floor_dungeon = false
	_current_arena_sealed = false
	if not _cached_nearby_stations.is_empty():
		_cached_nearby_stations = PackedStringArray()
		nearby_stations_changed.emit(_cached_nearby_stations)
	_local_player = null
	_local_visuals = null
	_camera = null
	_vfx_layer = null
	_corpse_marker = null
	_atmosphere_layer = null
	_current_atmosphere = null
	_was_near_vendor = false
	_was_near_bank = false
	_was_near_any_npc = false
	_active_chatter_npc = null
	_was_local_stealthed = false
	_afterimage_remaining = 0
	_afterimage_timer = 0.0
	_dungeon_state_initialized = false
	_boss_was_defeated = false
	_last_boss_pos = Vector2.ZERO
	_suppress_dissolve_ticks = 2
	_current_floor_id = ""
	_last_displacement_epoch = -1
	_last_local_snap = null
	_bot_pilot.reset()
	_clear_skill_buffer()
	if is_instance_valid(_current_floor):
		_current_floor.queue_free()
	_current_floor = null


func load_floor(floor_id: String, spawn_pos: Vector2, local_peer_id: int, layer_id: String = "hub") -> void:
	if not _floor_scenes.has(floor_id):
		push_error("ClientWorldController: Missing scene for floor_id '%s'" % floor_id)
		return

	var is_transition: bool = _has_loaded_initial_floor and not _current_floor_id.is_empty()
	clear_world()
	_current_floor_id = floor_id
	_current_layer_id = layer_id
	_local_peer_id = local_peer_id
	_has_loaded_initial_floor = true

	var packed: PackedScene = _floor_scenes[floor_id] as PackedScene
	_current_floor = packed.instantiate() as FloorBase
	add_child(_current_floor)

	var floor_cfg: FloorConfig = _floor_configs.get(floor_id, null) as FloorConfig
	_is_current_floor_dungeon = floor_cfg != null and floor_cfg.is_dungeon
	_current_arena_sealed = false
	_current_atmosphere = floor_cfg.atmosphere if floor_cfg != null else null
	if DisplayServer.get_name() != "headless" and _current_atmosphere != null:
		_atmosphere_layer = FloorAtmosphereLayer.new()
		_atmosphere_layer.name = "FloorAtmosphereLayer"
		_atmosphere_layer.set_bot_lightweight_mode(_bot_enabled)
		_current_floor.add_child(_atmosphere_layer)
		_atmosphere_layer.setup(_current_floor, _current_atmosphere)
	_apply_cached_npc_markers()

	_vfx_layer = CombatVfxLayer.new()
	_vfx_layer.name = "CombatVfxLayer"
	_vfx_layer.set_bot_lightweight_mode(_bot_enabled)
	_current_floor.add_child(_vfx_layer)

	# Pre-pool SkinnableCorpseProxy instances for this floor (zero runtime queue_free churn).
	_skinnable_corpse_pool.clear()
	if DisplayServer.get_name() != "headless":
		var corpse_root: Node2D = Node2D.new()
		corpse_root.name = "SkinnableCorpses"
		corpse_root.z_index = -1
		_current_floor.add_child(corpse_root)
		for _ci: int in range(SKINNABLE_CORPSE_POOL_SIZE):
			var cproxy: SkinnableCorpseProxy = SkinnableCorpseProxy.new()
			corpse_root.add_child(cproxy)
			_skinnable_corpse_pool.append(cproxy)

		_fishing_overlay = FishingLineOverlay.new()
		_fishing_overlay.name = "FishingLineOverlay"
		_fishing_overlay.local_peer_id = local_peer_id
		_fishing_overlay.peer_pos_resolver = _resolve_peer_world_pos
		_fishing_overlay.peer_facing_resolver = _resolve_peer_facing
		_fishing_overlay.peer_race_resolver = _resolve_peer_race
		_current_floor.add_child(_fishing_overlay)

		_world_gadget_pool.clear()
		var gadget_root: Node2D = Node2D.new()
		gadget_root.name = "ActiveWorldGadgets"
		gadget_root.z_index = 1
		_current_floor.add_child(gadget_root)
		for _gi: int in range(WORLD_GADGET_POOL_SIZE):
			var gproxy: WorldGadgetProxy = WorldGadgetProxy.new()
			gadget_root.add_child(gproxy)
			_world_gadget_pool.append(gproxy)

		if not _bot_enabled:
			_targeting_overlay = TargetingReticleOverlay.new()
			_targeting_overlay.name = "TargetingReticleOverlay"
			_current_floor.add_child(_targeting_overlay)

	_local_player = PLAYER_SCENE.instantiate() as PlayerController
	_local_player.name = "LocalPlayer_%d" % local_peer_id
	_local_player.peer_id = local_peer_id
	_local_player.use_local_input = false
	_current_floor.get_entities_container().add_child(_local_player)
	_local_player.reset_for_zone_transfer(spawn_pos)
	_local_player.is_ghost = _is_ghost
	if _pending_movement_config != null:
		_local_player.config = _pending_movement_config
	var pvis_node: Node = _local_player.get_node_or_null("Visuals")
	if pvis_node is PlayerVisuals:
		_local_visuals = pvis_node as PlayerVisuals
		if _current_atmosphere != null:
			_local_visuals.enable_personal_lantern(_current_atmosphere, false)

	_camera = FollowCamera.new()
	_camera.name = "FollowCamera"
	_current_floor.add_child(_camera)
	_camera.target_path = _camera.get_path_to(_local_player)
	var hbounds: Vector2 = _current_floor.get_horizontal_bounds()
	_camera.set_horizontal_bounds(hbounds.x, hbounds.y)
	_camera.set_target(_local_player)
	_camera.make_current()

	_sync_corpse_marker()
	_refresh_gathering_node_visuals()
	_refresh_fishing_pool_visuals()
	_refresh_explorer_cache_visuals()
	_refresh_lore_landmark_visuals()
	_update_zone_ambience()
	if is_transition and _audio_manager != null:
		_audio_manager.play_sfx("portal_chime", spawn_pos, spawn_pos, true, -1.5, true)


func set_corpse_state(is_ghost: bool, corpse_floor_id: String, corpse_pos: Vector2) -> void:
	var ghost_changed: bool = (_is_ghost != is_ghost)
	_is_ghost = is_ghost
	_corpse_floor_id = corpse_floor_id
	_corpse_pos = corpse_pos
	if _is_ghost:
		_clear_skill_buffer()
	if ghost_changed:
		_suppress_dissolve_ticks = 2
	if is_instance_valid(_local_player):
		_local_player.is_ghost = _is_ghost
		if ghost_changed:
			_local_player.sync_physics_interpolation_snap()
		if is_instance_valid(_local_visuals):
			_local_visuals.set_ghost_visual(_is_ghost)
	_sync_corpse_marker()
	_refresh_gathering_node_visuals()


func _sync_corpse_marker() -> void:
	if is_instance_valid(_corpse_marker):
		_corpse_marker.queue_free()
		_corpse_marker = null

	if not _is_ghost or _corpse_floor_id.is_empty() or _corpse_floor_id != _current_floor_id:
		return
	if not is_instance_valid(_current_floor):
		return

	_corpse_marker = CorpseMarker.new()
	_corpse_marker.name = "LocalCorpseMarker"
	_corpse_marker.global_position = _corpse_pos
	_current_floor.add_child(_corpse_marker)


func on_phase_changed(new_layer_id: String = "") -> void:
	_suppress_dissolve_ticks = 2
	if not new_layer_id.is_empty():
		_current_layer_id = new_layer_id
		_update_zone_ambience()
	# Seamless mid-stride phasing: keep floor, local player, and CorpseMarker intact; swap layer proxies.
	for proxy_val: Variant in _remote_proxies.values():
		var proxy: RemotePlayerProxy = proxy_val as RemotePlayerProxy
		if is_instance_valid(proxy):
			proxy.queue_free()
	_remote_proxies.clear()

	for enemy_val: Variant in _enemy_proxies.values():
		var eproxy: EnemyProxy = enemy_val as EnemyProxy
		if is_instance_valid(eproxy):
			eproxy.queue_free()
	_enemy_proxies.clear()

	for proj_val: Variant in _projectile_proxies.values():
		var pproxy: ProjectileProxy = proj_val as ProjectileProxy
		if is_instance_valid(pproxy):
			pproxy.queue_free()
	_projectile_proxies.clear()

	for trap_val: Variant in _trap_proxies.values():
		var tproxy: TrapProxy = trap_val as TrapProxy
		if is_instance_valid(tproxy):
			tproxy.queue_free()
	_trap_proxies.clear()

	# Deactivate pooled skinnable corpses & world gadgets in place (zero queue_free churn).
	for cproxy: SkinnableCorpseProxy in _skinnable_corpse_pool:
		if is_instance_valid(cproxy):
			cproxy.deactivate()
	for gproxy: WorldGadgetProxy in _world_gadget_pool:
		if is_instance_valid(gproxy):
			gproxy.deactivate()
	if is_instance_valid(_fishing_overlay):
		_fishing_overlay.clear_all()


func sync_active_gadgets(gadgets_data: Array) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var used: int = mini(gadgets_data.size(), _world_gadget_pool.size())
	for i: int in range(used):
		var gproxy: WorldGadgetProxy = _world_gadget_pool[i]
		if not is_instance_valid(gproxy):
			continue
		var entry: Array = gadgets_data[i] as Array
		if entry.size() < 9:
			gproxy.deactivate()
			continue
		gproxy.configure_gadget(
			int(entry[0]),
			str(entry[1]),
			Vector2(float(entry[2]), float(entry[3])),
			float(entry[4]),
			float(entry[5]),
			float(entry[6]),
			float(entry[7]),
			float(entry[8])
		)
	for i: int in range(used, _world_gadget_pool.size()):
		var gproxy: WorldGadgetProxy = _world_gadget_pool[i]
		if is_instance_valid(gproxy) and gproxy.active:
			gproxy.deactivate()


func sync_fishing_state(peer_id: int, phase: int, _pool_uid: String, bobber_pos: Vector2, bite_window_sec: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if is_instance_valid(_fishing_overlay):
		_fishing_overlay.set_peer_fishing(peer_id, phase, bobber_pos, bite_window_sec)


func _resolve_peer_world_pos(peer_id: int) -> Vector2:
	if peer_id == _local_peer_id and is_instance_valid(_local_player):
		return _local_player.global_position
	var rproxy: RemotePlayerProxy = _remote_proxies.get(peer_id, null) as RemotePlayerProxy
	if is_instance_valid(rproxy):
		return rproxy.global_position
	return Vector2.ZERO


func _resolve_peer_facing(peer_id: int) -> int:
	if peer_id == _local_peer_id and is_instance_valid(_local_player):
		return _local_player.facing
	var rproxy: RemotePlayerProxy = _remote_proxies.get(peer_id, null) as RemotePlayerProxy
	if is_instance_valid(rproxy):
		return rproxy.get_facing()
	return 1


func _resolve_peer_race(peer_id: int) -> String:
	if peer_id == _local_peer_id:
		if _last_local_snap != null and not _last_local_snap.race_id.is_empty():
			return _last_local_snap.race_id
		return "human"
	var rproxy: RemotePlayerProxy = _remote_proxies.get(peer_id, null) as RemotePlayerProxy
	if is_instance_valid(rproxy):
		return rproxy.get_race_id()
	return "human"


func set_local_tool_tiers(tiers: Dictionary) -> void:
	var changed: bool = false
	for k: String in ["mining", "logging", "botany", "skinning", "fishing"]:
		var next_v: int = int(tiers.get(k, -1))
		if int(_cached_tool_tiers.get(k, -1)) != next_v:
			_cached_tool_tiers[k] = next_v
			changed = true
	if not changed:
		return
	_refresh_gathering_node_visuals()
	_refresh_fishing_pool_visuals()
	var skin_tier: int = int(_cached_tool_tiers.get("skinning", -1))
	for cproxy: SkinnableCorpseProxy in _skinnable_corpse_pool:
		if is_instance_valid(cproxy):
			cproxy.set_local_tool_tier(skin_tier)


func is_local_channeling_activity() -> bool:
	if is_instance_valid(_fishing_overlay) and _fishing_overlay.is_peer_fishing(_local_peer_id):
		return true
	if _last_local_snap == null or _last_local_snap.is_ghost:
		return false
	var act: int = _last_local_snap.activity_kind
	return act != 0 and act != PlayerCombatState.ActivityKind.FISHING_REEL


func sync_skinnable_corpses(corpses_data: Array) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var used_count: int = mini(corpses_data.size(), _skinnable_corpse_pool.size())
	var skin_tier: int = int(_cached_tool_tiers.get("skinning", -1))
	for i: int in range(used_count):
		var cproxy: SkinnableCorpseProxy = _skinnable_corpse_pool[i]
		if not is_instance_valid(cproxy):
			continue
		var entry: Array = corpses_data[i] as Array
		if entry.size() < 7:
			cproxy.deactivate()
			continue
		var req_tool_t: int = int(entry[7]) if entry.size() >= 8 else 0
		cproxy.configure_corpse(
			int(entry[0]),
			str(entry[1]),
			str(entry[2]),
			int(entry[3]),
			Vector2(float(entry[4]), float(entry[5])),
			float(entry[6]),
			_cached_skinning_level,
			req_tool_t,
			skin_tier
		)
	for i: int in range(used_count, _skinnable_corpse_pool.size()):
		var cproxy: SkinnableCorpseProxy = _skinnable_corpse_pool[i]
		if is_instance_valid(cproxy) and cproxy.active:
			cproxy.deactivate()


func set_local_skinning_level(skin_lv: int) -> void:
	var clamped: int = maxi(1, skin_lv)
	if clamped == _cached_skinning_level:
		return
	_cached_skinning_level = clamped
	for cproxy: SkinnableCorpseProxy in _skinnable_corpse_pool:
		if is_instance_valid(cproxy) and cproxy.active:
			cproxy.refresh_skin_level(_cached_skinning_level)


func get_nearby_station_ids() -> PackedStringArray:
	return _cached_nearby_stations


func set_party_members(member_ids: Array[int]) -> void:
	_party_member_ids = member_ids.duplicate()
	for peer_val: Variant in _remote_proxies.keys():
		var pid: int = int(peer_val)
		var proxy: RemotePlayerProxy = _remote_proxies[pid] as RemotePlayerProxy
		if is_instance_valid(proxy):
			proxy.set_party_member(_party_member_ids.has(pid))


func set_ui_panel_blocks_skills(blocked: bool) -> void:
	_ui_panel_blocks_skills = blocked
	if blocked:
		_clear_skill_buffer()
		if _targeting_active:
			cancel_item_targeting()


func set_text_input_focused(focused: bool) -> void:
	_text_input_focused = focused
	if focused:
		_clear_skill_buffer()
		if _targeting_active:
			cancel_item_targeting()


func set_map_open(open: bool) -> void:
	_map_overlay_open = open
	if open:
		_clear_skill_buffer()
		if _targeting_active:
			cancel_item_targeting()


func is_item_targeting_active() -> bool:
	return _targeting_active


func get_targeting_item_id() -> String:
	return _targeting_item_id


func is_local_in_safe_hub() -> bool:
	if not is_instance_valid(_current_floor) or not is_instance_valid(_local_player):
		return _current_layer_id == "hub"
	if _current_layer_id == "hub":
		return true
	return CombatZoneRuntime.is_point_in_safe_hub(_current_floor, _local_player.global_position, _is_current_floor_dungeon)


func begin_item_targeting(item_id: String, latch_rmb_release: bool = false) -> bool:
	if _bot_enabled or _is_ghost or not is_instance_valid(_local_player):
		return false
	var cfg: ItemConfig = ItemRegistry.get_item(item_id)
	if cfg == null or not cfg.uses_world_targeting():
		return false
	_targeting_active = true
	_targeting_item_id = item_id
	_targeting_mode = int(cfg.targeting_mode)
	_targeting_range_px = cfg.throw_range_px if cfg.throw_range_px > 0.0 else (CombatZoneRuntime.BOMB_DEFAULT_RANGE_PX if cfg.targeting_mode == ItemConfig.TargetingMode.BALLISTIC_THROW else CombatZoneRuntime.GROUND_PLACE_DEFAULT_RANGE_PX)
	_targeting_effect_radius_px = cfg.effect_radius_px if cfg.effect_radius_px > 0.0 else 84.0
	if cfg.item_id == "gadget_prism_signal_flare":
		_targeting_accent_col = Color(0.38, 0.96, 1.0, 0.92)
	elif cfg.item_id == "gadget_clockwork_decoy":
		_targeting_accent_col = Color(0.98, 0.80, 0.30, 0.92)
	else:
		_targeting_accent_col = Color(1.0, 0.72, 0.24, 0.92)
	# Guardrail #1: Latch opening RMB (e.g., Bag right-click) until released so same-frame RMB never auto-cancels!
	_suppress_rmb_until_release = latch_rmb_release or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
	_clear_skill_buffer()
	if is_instance_valid(_vfx_layer):
		_vfx_layer.set_aim_reticle(false, Vector2.ZERO)
	_update_targeting_overlay_now()
	item_targeting_changed.emit(true, _targeting_item_id)
	return true


func cancel_item_targeting() -> void:
	if not _targeting_active:
		return
	_targeting_active = false
	_targeting_item_id = ""
	_targeting_last_result = {}
	if is_instance_valid(_targeting_overlay):
		_targeting_overlay.hide_reticle()
	item_targeting_changed.emit(false, "")


func confirm_item_targeting_at_cursor() -> bool:
	if not _targeting_active or not is_instance_valid(_local_player):
		return false
	_update_targeting_overlay_now()
	var is_valid: bool = bool(_targeting_last_result.get("valid", false))
	var tpos: Vector2 = _targeting_last_result.get("target_pos", _local_player.get_global_mouse_position()) as Vector2
	var reason: String = str(_targeting_last_result.get("reason", ""))
	if not is_valid:
		# Guardrail #2: Crimson/blocked click refuses cleanly without consuming item or exiting Targeting Mode!
		targeted_item_rejected.emit(reason if not reason.is_empty() else "Cannot place there.")
		return false
	var confirmed_id: String = _targeting_item_id
	# Guardrail #1: 1-frame LMB release latch so confirming a throw never fires a stray basic weapon attack!
	_suppress_lmb_until_release = true
	cancel_item_targeting()
	targeted_item_confirmed.emit(confirmed_id, tpos)
	return true


func _update_targeting_overlay_now() -> void:
	if not _targeting_active or not is_instance_valid(_local_player):
		return
	var feet_pos: Vector2 = _local_player.global_position
	var mouse_world: Vector2 = _local_player.get_global_mouse_position()
	var race_id: String = _last_local_snap.race_id if _last_local_snap != null else "human"
	var rcfg: RaceConfig = RaceRegistry.get_race(race_id)
	var wep_off: Vector2i = rcfg.get_slot_offset("weapon") if rcfg != null else Vector2i.ZERO
	if is_instance_valid(_targeting_overlay):
		_targeting_last_result = _targeting_overlay.update_preview(
			_targeting_mode,
			feet_pos,
			mouse_world,
			_targeting_range_px,
			_targeting_effect_radius_px,
			_current_floor,
			_is_current_floor_dungeon,
			_current_arena_sealed,
			wep_off,
			_local_player.facing,
			_targeting_accent_col
		)
	else:
		# Headless fallback verdict for automated verification tests.
		if _targeting_mode == int(ItemConfig.TargetingMode.BALLISTIC_THROW):
			var launch: Dictionary = CombatZoneRuntime.compute_ballistic_launch(feet_pos, mouse_world, _targeting_range_px, wep_off, _local_player.facing)
			var clamped_t: Vector2 = launch.get("target_pos", mouse_world) as Vector2
			var ok_b: bool = not CombatZoneRuntime.is_point_in_safe_hub(_current_floor, feet_pos, _is_current_floor_dungeon) and not CombatZoneRuntime.is_point_in_safe_hub(_current_floor, clamped_t, _is_current_floor_dungeon)
			_targeting_last_result = {"valid": ok_b, "target_pos": clamped_t, "reason": "" if ok_b else "Safe Zone Hub"}
		else:
			var space_st: PhysicsDirectSpaceState2D = _local_player.get_world_2d().direct_space_state if _local_player.is_inside_tree() and _local_player.get_world_2d() != null else null
			var gp_chk: Dictionary = CombatZoneRuntime.validate_ground_place_target(
				_current_floor,
				space_st,
				feet_pos,
				mouse_world,
				_targeting_range_px,
				_is_current_floor_dungeon,
				_current_arena_sealed,
				_local_player.facing
			)
			_targeting_last_result = {
				"valid": bool(gp_chk.get("ok", false)),
				"target_pos": gp_chk.get("position", mouse_world) as Vector2,
				"reason": str(gp_chk.get("reason", "")),
			}


func _unhandled_input(event: InputEvent) -> void:
	if not _targeting_active:
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if not mb.pressed:
			if mb.button_index == MOUSE_BUTTON_LEFT:
				_suppress_lmb_until_release = false
			elif mb.button_index == MOUSE_BUTTON_RIGHT:
				_suppress_rmb_until_release = false
			return
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			if _suppress_rmb_until_release:
				get_viewport().set_input_as_handled()
				return
			cancel_item_targeting()
			get_viewport().set_input_as_handled()
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			# Guardrail #1: Never fire a throw when clicking over interactive HUD controls!
			if _is_pointer_over_interactive_ui():
				return
			confirm_item_targeting_at_cursor()
			get_viewport().set_input_as_handled()
			return


func _get_camera_world_x_bounds() -> Vector2:
	if not is_instance_valid(_camera):
		return Vector2(-99999.0, 99999.0)
	var vp: Viewport = _camera.get_viewport()
	if vp == null:
		return Vector2(-99999.0, 99999.0)
	var vp_w: float = vp.get_visible_rect().size.x
	var safe_zoom: float = maxf(0.1, _camera.zoom.x)
	var half_w: float = (vp_w * 0.5) / safe_zoom
	var center_x: float = _camera.get_screen_center_position().x
	return Vector2(center_x - half_w + 8.0, center_x + half_w - 8.0)


func show_local_speech_bubble(sender_peer_id: int, text: String) -> void:
	var pretty: String = ChatBox.prettify_item_tokens(text)
	var cam_x: Vector2 = _get_camera_world_x_bounds()
	if sender_peer_id == _local_peer_id:
		if is_instance_valid(_local_player):
			var pvis: Node = _local_player.get_node_or_null("Visuals")
			if pvis is PlayerVisuals:
				(pvis as PlayerVisuals).show_speech_bubble(pretty, cam_x.x, cam_x.y)
		return
	if _remote_proxies.has(sender_peer_id):
		var proxy: RemotePlayerProxy = _remote_proxies[sender_peer_id] as RemotePlayerProxy
		if is_instance_valid(proxy):
			proxy.show_speech_bubble(pretty, cam_x.x, cam_x.y)


func find_nearest_interactable_peer(max_dist: float = PEER_INTERACT_RADIUS) -> Dictionary:
	if not is_instance_valid(_local_player):
		return {}
	var best_peer: int = 0
	var best_dist: float = max_dist
	var best_ghost: bool = false
	var best_screen: Vector2 = Vector2.ZERO
	var my_pos: Vector2 = _local_player.global_position
	var xform: Transform2D = _local_player.get_viewport().get_canvas_transform()

	for pid_val: Variant in _remote_proxies.keys():
		var pid: int = int(pid_val)
		var proxy: RemotePlayerProxy = _remote_proxies[pid] as RemotePlayerProxy
		if not is_instance_valid(proxy):
			continue
		if proxy.is_stealthed_peer() and not proxy.is_party_member():
			continue
		var d: float = my_pos.distance_to(proxy.global_position)
		if d <= best_dist:
			best_dist = d
			best_peer = pid
			best_ghost = proxy.is_ghost_peer()
			best_screen = xform * (proxy.global_position + Vector2(16.0, -54.0))

	if best_peer <= 0:
		return {}
	return {
		"peer_id": best_peer,
		"is_ghost": best_ghost,
		"screen_pos": best_screen,
	}


func is_local_ghost() -> bool:
	return _is_ghost


func set_audio_manager(manager: CombatAudioManager) -> void:
	_audio_manager = manager
	_update_zone_ambience()


func _update_zone_ambience() -> void:
	if _audio_manager == null or _current_atmosphere == null:
		return
	var amb_id: String = _current_atmosphere.ambience_hub_id if _current_layer_id == "hub" else _current_atmosphere.ambience_wild_id
	if not amb_id.is_empty():
		_audio_manager.set_ambience(amb_id, 0.85)


func set_local_movement_config(cfg: MovementConfig) -> void:
	_pending_movement_config = cfg
	if is_instance_valid(_local_player) and cfg != null:
		_local_player.config = cfg


func set_bot_enabled(enabled: bool) -> void:
	_bot_enabled = enabled
	_bot_pilot.reset()
	_clear_skill_buffer()
	if is_instance_valid(_atmosphere_layer):
		_atmosphere_layer.set_bot_lightweight_mode(_bot_enabled)
	if is_instance_valid(_vfx_layer):
		_vfx_layer.set_bot_lightweight_mode(_bot_enabled)
		if _bot_enabled:
			_vfx_layer.set_aim_reticle(false, Vector2.ZERO)
	for proxy_val: Variant in _remote_proxies.values():
		var proxy: RemotePlayerProxy = proxy_val as RemotePlayerProxy
		if is_instance_valid(proxy):
			proxy.set_lantern_enabled(not _bot_enabled)


func get_active_light_count() -> int:
	var total: int = 0
	if is_instance_valid(_atmosphere_layer):
		total += _atmosphere_layer.get_active_light_count()
	if is_instance_valid(_local_visuals) and _local_visuals.is_lantern_active():
		total += 1
	for proxy_val: Variant in _remote_proxies.values():
		var proxy: RemotePlayerProxy = proxy_val as RemotePlayerProxy
		if is_instance_valid(proxy) and proxy.is_lantern_active():
			total += 1
	return total


func _clear_skill_buffer() -> void:
	_buffered_skill_slot = -1
	_buffered_skill_timer = 0.0


func is_bot_enabled() -> bool:
	return _bot_enabled


func apply_dungeon_state(arena_sealed: bool, boss_defeated: bool) -> void:
	if not is_instance_valid(_current_floor):
		return
	var newly_slain: bool = _dungeon_state_initialized and boss_defeated and not _boss_was_defeated
	_dungeon_state_initialized = true
	_boss_was_defeated = boss_defeated
	_current_arena_sealed = arena_sealed
	_current_floor.set_arena_sealed(arena_sealed)
	_current_floor.set_boss_defeated(boss_defeated)

	# Guardrail: Fire boss shatter, trauma, and "STONEBACK MATRIARCH SLAIN" strictly on true live boss kill!
	if newly_slain:
		var bpos: Vector2 = _last_boss_pos if _last_boss_pos != Vector2.ZERO else get_local_player_position()
		for uid_val: Variant in _enemy_proxies.keys():
			var uid: int = int(uid_val)
			var ep: EnemyProxy = _enemy_proxies[uid] as EnemyProxy
			if is_instance_valid(ep) and ep.is_boss:
				bpos = ep.global_position
				_enemy_proxies.erase(uid)
				ep.start_defeat_dissolve(true)
				break
		if is_instance_valid(_vfx_layer):
			_vfx_layer.spawn_defeat_burst(bpos, true)
		if is_instance_valid(_camera):
			_camera.add_trauma(0.55, Vector2(0.0, -1.0))
		if _audio_manager != null:
			_audio_manager.play_sfx("boss_shatter", bpos, get_local_player_position(), true, 0.5, true)
		boss_slain.emit("Stoneback Matriarch")


func has_active_player() -> bool:
	return is_instance_valid(_local_player)


func get_current_floor() -> FloorBase:
	return _current_floor


func get_local_player_position() -> Vector2:
	if is_instance_valid(_local_player):
		return _local_player.global_position
	return Vector2.ZERO


func get_corpse_info() -> Dictionary:
	return {
		"is_ghost": _is_ghost,
		"floor_id": _corpse_floor_id,
		"position": _corpse_pos,
	}


func set_personal_node_cooldowns(cooldowns_by_uid: Dictionary) -> void:
	_personal_node_cooldowns = cooldowns_by_uid.duplicate()
	_refresh_gathering_node_visuals()


func _refresh_gathering_node_visuals() -> void:
	if not is_instance_valid(_current_floor):
		return
	for node: GatheringNode in _current_floor.get_gathering_nodes():
		var rem: float = float(_personal_node_cooldowns.get(node.node_uid, 0.0))
		node.set_personal_cooldown(rem)
		if node.config != null:
			node.set_local_tool_tier(int(_cached_tool_tiers.get(node.config.profession_id, -1)))


func _refresh_fishing_pool_visuals() -> void:
	if not is_instance_valid(_current_floor):
		return
	var rod_tier: int = int(_cached_tool_tiers.get("fishing", -1))
	for pool: FishingPool in _current_floor.get_fishing_pools():
		pool.set_local_tool_tier(rod_tier)


func set_personal_cache_cooldowns(cooldowns_by_uid: Dictionary) -> void:
	_personal_cache_cooldowns = cooldowns_by_uid.duplicate()
	_refresh_explorer_cache_visuals()


func _refresh_explorer_cache_visuals() -> void:
	if not is_instance_valid(_current_floor):
		return
	for cache: ExplorerCache in _current_floor.get_explorer_caches():
		var rem: float = float(_personal_cache_cooldowns.get(cache.cache_uid, 0.0))
		cache.set_personal_cooldown(rem)


func set_discovered_landmarks(discovered: PackedStringArray) -> void:
	_discovered_landmarks.clear()
	for lid: String in discovered:
		_discovered_landmarks[lid] = true
	_refresh_lore_landmark_visuals()


func _refresh_lore_landmark_visuals() -> void:
	if not is_instance_valid(_current_floor):
		return
	for lm: LoreLandmark in _current_floor.get_lore_landmarks():
		lm.set_discovered(_discovered_landmarks.has(lm.get_landmark_id()))


func sample_and_predict(delta: float) -> Array:
	if not is_instance_valid(_local_player):
		return []

	var seq: int = _next_input_seq
	_next_input_seq += 1

	var frame: PlayerInputFrame = null
	if _bot_enabled:
		var enemy_list: Array[EnemyProxy] = []
		for e_val: Variant in _enemy_proxies.values():
			if e_val is EnemyProxy:
				enemy_list.append(e_val as EnemyProxy)
		var remote_list: Array[RemotePlayerProxy] = []
		for r_val: Variant in _remote_proxies.values():
			if r_val is RemotePlayerProxy:
				remote_list.append(r_val as RemotePlayerProxy)
		frame = _bot_pilot.generate_frame(seq, delta, _local_player, _last_local_snap, enemy_list, remote_list)
	elif _text_input_focused or _map_overlay_open:
		# Global Text-Focus & Map-Panning Suppression: neutral zero-input frame while typing or panning Map [M].
		_clear_skill_buffer()
		frame = PlayerInputFrame.new()
		frame.seq = seq
		frame.aim_dir = Vector2(float(_local_player.facing), 0.0)
		if is_instance_valid(_vfx_layer):
			_vfx_layer.set_aim_reticle(false, Vector2.ZERO)
	else:
		var player_center: Vector2 = _local_player.global_position + Vector2(0.0, -24.0)
		var mouse_world: Vector2 = _local_player.get_global_mouse_position()
		var aim_vec: Vector2 = mouse_world - player_center
		var move_input: float = Input.get_axis(&"move_left", &"move_right")
		var local_class_id: String = _last_local_snap.class_id if _last_local_snap != null else "knight"

		# Forgiving facing/aim: check equipped weapon ranged flag for crisp melee vs. ranged reticle behavior.
		var is_ranged_weapon_equipped: bool = false
		if _last_local_snap != null:
			var wid_aim: String = str(_last_local_snap.equipped_item_ids.get("weapon", ""))
			if not wid_aim.is_empty():
				var wcfg_aim: ItemConfig = ItemRegistry.get_item(wid_aim)
				if wcfg_aim != null:
					is_ranged_weapon_equipped = bool(wcfg_aim.get_effective_attack_profile().get("is_ranged", false))
		var is_ranged_aim_class: bool = is_ranged_weapon_equipped or (local_class_id == "wizard" or local_class_id == "trapper" or local_class_id == "mystic")
		var aim_dir: Vector2 = Vector2(float(_local_player.facing), 0.0)
		if is_ranged_weapon_equipped or (local_class_id == "wizard" or local_class_id == "mystic"):
			if aim_vec.length_squared() >= 36.0:
				aim_dir = aim_vec.normalized()
			elif absf(move_input) > 0.1:
				aim_dir = Vector2(signf(move_input), 0.0)
		else:
			if absf(aim_vec.x) >= 6.0:
				aim_dir = Vector2(signf(aim_vec.x), 0.0)
			elif absf(move_input) > 0.1:
				aim_dir = Vector2(signf(move_input), 0.0)

		# Subtle client-only mouse-aim reticle for ranged weapons / casters (disabled when item targeting or UI panels open).
		if is_instance_valid(_vfx_layer):
			var show_reticle: bool = is_ranged_aim_class and not _is_ghost and not _ui_panel_blocks_skills and not _targeting_active
			_vfx_layer.set_aim_reticle(show_reticle, mouse_world)

		# Clear mouse-button latches once physical buttons are released.
		if _suppress_lmb_until_release and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			_suppress_lmb_until_release = false
		if _suppress_rmb_until_release and not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
			_suppress_rmb_until_release = false

		# Suppress ALL combat skills while any UI panel (M, C, T, I, Vendor) is open,
		# and suppress LMB/RMB while Targeting Mode is active, LMB release latch is held, or hovering HUD buttons.
		var allow_all_skills: bool = not _ui_panel_blocks_skills
		var allow_mouse_skills: bool = (
			allow_all_skills
			and not _targeting_active
			and not _suppress_lmb_until_release
			and not _is_pointer_over_interactive_ui()
		)
		frame = PlayerInputFrame.sample_local(seq, aim_dir, allow_mouse_skills, allow_all_skills)

		# Auto-cancel Targeting Mode cleanly on Dodge Roll, Ladder Climb, Ghost, or UI overlay.
		if _targeting_active:
			if (
				_is_ghost
				or _ui_panel_blocks_skills
				or frame.dodge_just_pressed
				or _local_player.current_state == PlayerController.MoveState.DODGE_ROLL
				or _local_player.current_state == PlayerController.MoveState.CLIMB
			):
				cancel_item_targeting()
			else:
				_update_targeting_overlay_now()

		# Buffer hygiene & 140 ms skill input buffer:
		# Clear stale buffered attacks immediately on Dodge Roll, Ghost state, or defensive RMB cancel.
		if _is_ghost or _ui_panel_blocks_skills or frame.dodge_just_pressed:
			_clear_skill_buffer()
		elif frame.skill_slot_pressed == 1 and (local_class_id == "knight" or local_class_id == "wizard" or local_class_id == "bandit" or local_class_id == "trapper"):
			# Defensive RMB (Block / Blink / Vanish / Disengage Vault) cancels any buffered offensive press immediately.
			_clear_skill_buffer()
		elif frame.skill_slot_pressed >= 0:
			if _is_local_skill_ready(frame.skill_slot_pressed):
				_clear_skill_buffer()
			else:
				_buffered_skill_slot = frame.skill_slot_pressed
				_buffered_skill_timer = SKILL_BUFFER_WINDOW_SEC
				_buffered_aim_dir = frame.aim_dir
				frame.skill_slot_pressed = -1
		elif _buffered_skill_slot >= 0:
			_buffered_skill_timer -= delta
			if _buffered_skill_timer <= 0.0:
				_clear_skill_buffer()
			elif _is_local_skill_ready(_buffered_skill_slot):
				frame.skill_slot_pressed = _buffered_skill_slot
				# Fix Bug #4: Refresh buffered skill aim to live turnaround/cursor direction when firing!
				frame.aim_dir = aim_dir if aim_dir.length_squared() > 0.001 else _buffered_aim_dir
				_clear_skill_buffer()

	# Fix Bug #1 & #2: Predict immediate facing lock on local basic/offensive skill press so 1-frame turnarounds stay synced.
	if frame.skill_slot_pressed >= 0 and not _is_ghost and not frame.dodge_just_pressed:
		if absf(frame.aim_dir.x) > 0.05:
			var pred_dir: int = 1 if frame.aim_dir.x > 0.0 else -1
			var is_def_rmb: bool = frame.skill_slot_pressed == 1 and _last_local_snap != null and (_last_local_snap.class_id == "knight" or _last_local_snap.class_id == "wizard" or _last_local_snap.class_id == "bandit" or _last_local_snap.class_id == "trapper")
			if is_def_rmb:
				_local_player.clear_attack_facing_lock()
				_local_player.set_facing_direct(pred_dir)
			else:
				_local_player.lock_attack_facing(pred_dir, PlayerController.ATTACK_FACING_LOCK_MIN_SEC)

	var prev_state: PlayerController.MoveState = _local_player.current_state
	var prev_vy: float = _local_player.velocity.y
	_local_player.step_simulation(frame, delta)
	if is_instance_valid(_vfx_layer):
		_vfx_layer.set_local_player_position(_local_player.global_position)
	_step_local_movement_feedback(prev_state, prev_vy, delta)

	_pending_inputs.append(frame)
	_predicted_positions[seq] = _local_player.global_position

	while _pending_inputs.size() > MAX_PENDING_INPUTS:
		var dropped: PlayerInputFrame = _pending_inputs.pop_front() as PlayerInputFrame
		_predicted_positions.erase(dropped.seq)

	_update_world_prompts(delta)

	var batch: Array = []
	var start_idx: int = maxi(0, _pending_inputs.size() - REDUNDANT_INPUT_SEND_COUNT)
	for i: int in range(start_idx, _pending_inputs.size()):
		batch.append(_pending_inputs[i].to_packet())
	return batch


func _step_local_movement_feedback(prev_state: PlayerController.MoveState, prev_vy: float, delta: float) -> void:
	# Guardrail: Ghosts are completely silent and leave zero dust puffs.
	if _is_ghost or not is_instance_valid(_local_player):
		return
	var curr_state: PlayerController.MoveState = _local_player.current_state
	var feet_pos: Vector2 = _local_player.global_position

	if curr_state != prev_state:
		if curr_state == PlayerController.MoveState.JUMP:
			if is_instance_valid(_vfx_layer):
				_vfx_layer.spawn_dust_burst(feet_pos, 5, 58.0, 44.0)
			if _audio_manager != null:
				_audio_manager.play_movement_sfx("jump_whoosh", feet_pos, feet_pos, true, -2.0)
		elif (
			(prev_state == PlayerController.MoveState.FALL or prev_state == PlayerController.MoveState.JUMP)
			and (
				curr_state == PlayerController.MoveState.IDLE
				or curr_state == PlayerController.MoveState.WALK
				or curr_state == PlayerController.MoveState.RUN
				or curr_state == PlayerController.MoveState.CROUCH
			)
		):
			var impact_speed: float = maxf(180.0, absf(prev_vy))
			var impact_t: float = clampf((impact_speed - 140.0) / 520.0, 0.0, 1.0)
			var visuals_node: Node = _local_player.get_node_or_null("Visuals")
			if visuals_node is PlayerVisuals:
				(visuals_node as PlayerVisuals).trigger_land_squash(impact_speed)
			if is_instance_valid(_vfx_layer):
				_vfx_layer.spawn_dust_burst(feet_pos, int(lerpf(4.0, 9.0, impact_t)), lerpf(55.0, 115.0, impact_t), lerpf(32.0, 58.0, impact_t))
			if _audio_manager != null:
				_audio_manager.play_movement_sfx("land_thud", feet_pos, feet_pos, true, lerpf(-6.5, 0.5, impact_t))
		elif curr_state == PlayerController.MoveState.MANTLE:
			if is_instance_valid(_vfx_layer):
				_vfx_layer.spawn_dust_burst(feet_pos + Vector2(float(_local_player.facing) * 10.0, -30.0), 4, 42.0, 36.0)
			if _audio_manager != null:
				_audio_manager.play_movement_sfx("mantle_scuff", feet_pos, feet_pos, true, -2.5)
		elif curr_state == PlayerController.MoveState.DODGE_ROLL:
			if is_instance_valid(_vfx_layer):
				_vfx_layer.spawn_dust_burst(feet_pos, 6, 75.0, 35.0)
			if _audio_manager != null:
				_audio_manager.play_movement_sfx("dodge_whoosh", feet_pos, feet_pos, true, -2.0)
			_trigger_local_afterimage_burst(4, Color(0.58, 0.88, 1.0, 0.52))

	# Step staggered silhouette afterimages during Dodge Roll, Arcane Blink, or Bandit Vanish.
	if _afterimage_remaining > 0:
		_afterimage_timer -= delta
		if _afterimage_timer <= 0.0:
			_afterimage_timer = 0.045
			_afterimage_remaining -= 1
			if is_instance_valid(_vfx_layer) and is_instance_valid(_local_visuals):
				_vfx_layer.spawn_silhouette_afterimage(feet_pos, _local_visuals.get_silhouette_snapshot(), _afterimage_tint, 0.22)

	# Cadenced Walk vs. Auto-Run footsteps (+ subtle Auto-Run dust puffs, moss steps on Floor 2).
	if curr_state == PlayerController.MoveState.WALK or curr_state == PlayerController.MoveState.RUN:
		var is_run: bool = (curr_state == PlayerController.MoveState.RUN)
		var cadence: float = 0.24 if is_run else 0.36
		_local_step_timer -= delta
		if _local_step_timer <= 0.0:
			_local_step_timer = cadence
			if _audio_manager != null:
				var step_sfx: String = "footstep_moss" if _current_floor_id == "floor_04" else "footstep_stone"
				_audio_manager.play_movement_sfx(step_sfx, feet_pos, feet_pos, true, -18.0 if is_run else -20.5)
			if is_run and is_instance_valid(_vfx_layer):
				_vfx_layer.spawn_dust_burst(feet_pos, 2, 34.0, 26.0)
	else:
		_local_step_timer = 0.08

	# Ladder rung taps while climbing vertically.
	if curr_state == PlayerController.MoveState.CLIMB and absf(_local_player.velocity.y) > 20.0:
		_local_ladder_timer -= delta
		if _local_ladder_timer <= 0.0:
			_local_ladder_timer = 0.24
			if _audio_manager != null:
				_audio_manager.play_movement_sfx("ladder_tap", feet_pos, feet_pos, true, -4.5)
	else:
		_local_ladder_timer = 0.06

	# Rhythmic gathering & crafting activity sounds & pooled particle bursts (Slice 0.24).
	var cur_act: int = 0
	if _last_local_snap != null and not _last_local_snap.is_ghost:
		cur_act = _last_local_snap.activity_kind
	var has_rhythmic_beat: bool = (
		cur_act == PlayerCombatState.ActivityKind.MINING
		or cur_act == PlayerCombatState.ActivityKind.LOGGING
		or cur_act == PlayerCombatState.ActivityKind.BOTANY
		or cur_act == PlayerCombatState.ActivityKind.SKINNING
		or cur_act == PlayerCombatState.ActivityKind.CRAFT_SMITH
		or cur_act == PlayerCombatState.ActivityKind.CRAFT_COOK
		or cur_act == PlayerCombatState.ActivityKind.CRAFT_ALCHEMY
		or cur_act == PlayerCombatState.ActivityKind.CRAFT_GENERAL
	)
	if has_rhythmic_beat:
		if cur_act != _last_local_activity_kind:
			_local_gather_timer = 0.0
		_local_gather_timer -= delta
		if _local_gather_timer <= 0.0:
			_local_gather_timer = 0.54
			_emit_activity_feedback_beat(cur_act, feet_pos, float(_local_player.facing), true)
	else:
		_local_gather_timer = 0.0
	_last_local_activity_kind = cur_act


func _emit_activity_feedback_beat(act_kind: int, feet_pos: Vector2, dir_x: float, is_local_actor: bool) -> void:
	var sfx_id: String = ""
	var puff_col: Color = Color(0.95, 0.88, 0.68, 0.88)
	var puff_y: float = -16.0
	var puff_cnt: int = 4 if is_local_actor else 3
	match act_kind:
		PlayerCombatState.ActivityKind.MINING:
			sfx_id = "gather_mine"
			puff_col = Color(1.0, 0.84, 0.44, 0.94)
			puff_y = -12.0
		PlayerCombatState.ActivityKind.LOGGING:
			sfx_id = "gather_chop"
			puff_col = Color(0.78, 0.56, 0.34, 0.92)
			puff_y = -18.0
		PlayerCombatState.ActivityKind.BOTANY:
			sfx_id = "gather_herb"
			puff_col = Color(0.36, 0.96, 0.72, 0.90)
			puff_y = -10.0
		PlayerCombatState.ActivityKind.SKINNING:
			sfx_id = "gather_skin"
			puff_col = Color(0.96, 0.82, 0.48, 0.90)
			puff_y = -9.0
		PlayerCombatState.ActivityKind.CRAFT_SMITH:
			sfx_id = "craft_anvil_tap"
			puff_col = Color(1.0, 0.68, 0.24, 0.95)
			puff_y = -18.0
		PlayerCombatState.ActivityKind.CRAFT_COOK:
			sfx_id = "craft_sizzle"
			puff_col = Color(0.94, 0.88, 0.74, 0.82)
			puff_y = -20.0
		PlayerCombatState.ActivityKind.CRAFT_ALCHEMY:
			sfx_id = "craft_bubble"
			puff_col = Color(0.42, 0.96, 0.88, 0.90)
			puff_y = -22.0
		PlayerCombatState.ActivityKind.CRAFT_GENERAL:
			sfx_id = "craft_work"
			puff_col = Color(0.92, 0.84, 0.64, 0.86)
			puff_y = -18.0
		_:
			return
	if _audio_manager != null and not sfx_id.is_empty():
		var listener_pos: Vector2 = feet_pos if is_local_actor else get_local_player_position()
		_audio_manager.play_movement_sfx(sfx_id, feet_pos, listener_pos, is_local_actor, -1.8 if is_local_actor else -2.6)
	if is_instance_valid(_vfx_layer):
		var sign_x: float = 1.0 if dir_x >= 0.0 else -1.0
		_vfx_layer.spawn_dust_burst(feet_pos + Vector2(sign_x * 15.0, puff_y), puff_cnt, 48.0, 46.0, puff_col)


func _on_remote_movement_feedback(kind: String, world_pos: Vector2, intensity: float) -> void:
	var listener_pos: Vector2 = get_local_player_position()
	if kind == "jump":
		if is_instance_valid(_vfx_layer):
			_vfx_layer.spawn_dust_burst(world_pos, 3, 44.0, 34.0)
		if _audio_manager != null:
			_audio_manager.play_movement_sfx("jump_whoosh", world_pos, listener_pos, false, -3.0)
	elif kind == "land":
		if is_instance_valid(_vfx_layer):
			_vfx_layer.spawn_dust_burst(world_pos, maxi(3, int(roundf(5.0 * intensity))), 64.0, 36.0)
		if _audio_manager != null:
			_audio_manager.play_movement_sfx("land_thud", world_pos, listener_pos, false, lerpf(-6.0, -1.0, intensity))
	elif kind == "mantle":
		if _audio_manager != null:
			_audio_manager.play_movement_sfx("mantle_scuff", world_pos, listener_pos, false, -3.0)
	elif kind.begins_with("act_"):
		var r_act: int = 0
		match kind:
			"act_mine":
				r_act = PlayerCombatState.ActivityKind.MINING
			"act_chop":
				r_act = PlayerCombatState.ActivityKind.LOGGING
			"act_botany":
				r_act = PlayerCombatState.ActivityKind.BOTANY
			"act_skin":
				r_act = PlayerCombatState.ActivityKind.SKINNING
			"act_smith":
				r_act = PlayerCombatState.ActivityKind.CRAFT_SMITH
			"act_cook":
				r_act = PlayerCombatState.ActivityKind.CRAFT_COOK
			"act_alchemy":
				r_act = PlayerCombatState.ActivityKind.CRAFT_ALCHEMY
			"act_general":
				r_act = PlayerCombatState.ActivityKind.CRAFT_GENERAL
		if r_act != 0:
			_emit_activity_feedback_beat(r_act, world_pos, intensity, false)
	elif kind == "step_run" or kind == "step_walk":
		if _audio_manager != null:
			var r_step_sfx: String = "footstep_moss" if _current_floor_id == "floor_04" else "footstep_stone"
			_audio_manager.play_movement_sfx(r_step_sfx, world_pos, listener_pos, false, -18.5 if kind == "step_run" else -20.5)
		if kind == "step_run" and is_instance_valid(_vfx_layer):
			_vfx_layer.spawn_dust_burst(world_pos, 2, 26.0, 20.0)


func _trigger_local_afterimage_burst(count: int, tint: Color) -> void:
	if _bot_enabled or _is_ghost or not is_instance_valid(_local_player) or not is_instance_valid(_local_visuals):
		return
	if is_instance_valid(_vfx_layer):
		_vfx_layer.spawn_silhouette_afterimage(_local_player.global_position, _local_visuals.get_silhouette_snapshot(), tint, 0.24)
	_afterimage_tint = tint
	_afterimage_remaining = maxi(0, count - 1)
	_afterimage_timer = 0.045


func _is_pointer_over_interactive_ui() -> bool:
	var hovered: Control = get_viewport().gui_get_hovered_control()
	if hovered == null:
		return false
	# Guardrail: Keep unfocused non-link areas of ChatBox LogText transparent to LMB/RMB world combat.
	if hovered.name == "LogText":
		return ChatBox.is_hovering_item_link() or ChatBox.is_input_active()
	if hovered is BaseButton or hovered is LineEdit:
		return true
	var curr: Node = hovered
	while curr != null:
		if curr is CanvasLayer:
			return true
		curr = curr.get_parent()
	return false


func apply_world_snapshot(
	local_peer_id: int,
	player_packets: Array,
	enemy_packets: Array,
	proj_packets: Array,
	fixed_delta: float,
	trap_packets: Array = []
) -> Dictionary:
	if not is_instance_valid(_current_floor) or not is_instance_valid(_local_player):
		return {"local_player": null, "boss": null}

	var local_snap: PlayerSnapshot = null
	var seen_remotes: Dictionary = {}

	for pkt_val: Variant in player_packets:
		var snap: PlayerSnapshot = PlayerSnapshot.from_packet(pkt_val as Array)
		if snap.peer_id == local_peer_id:
			local_snap = snap
			_last_local_snap = snap
			var next_lvl: int = maxi(1, snap.level)
			if next_lvl != _cached_local_level:
				_cached_local_level = next_lvl
				for e_val: Variant in _enemy_proxies.values():
					if e_val is EnemyProxy and is_instance_valid(e_val):
						(e_val as EnemyProxy).set_viewer_level(_cached_local_level)
			_reconcile_local_player(snap, fixed_delta)
		elif snap.peer_id > 0:
			seen_remotes[snap.peer_id] = true
			_update_remote_peer(snap)

	var to_remove_remotes: Array[int] = []
	for existing_val: Variant in _remote_proxies.keys():
		var pid: int = int(existing_val)
		if not seen_remotes.has(pid):
			to_remove_remotes.append(pid)
	for pid: int in to_remove_remotes:
		var proxy: RemotePlayerProxy = _remote_proxies[pid] as RemotePlayerProxy
		_remote_proxies.erase(pid)
		if is_instance_valid(proxy):
			proxy.queue_free()

	var boss_snap: EnemySnapshot = _sync_enemies(enemy_packets)
	if is_instance_valid(_atmosphere_layer):
		_atmosphere_layer.set_boss_phase_2(boss_snap != null and boss_snap.boss_phase >= 2)
	_sync_projectiles(proj_packets)
	_sync_traps(trap_packets)
	return {"local_player": local_snap, "boss": boss_snap}


func _is_local_skill_ready(slot_index: int) -> bool:
	if _is_ghost or not is_instance_valid(_local_player) or _last_local_snap == null:
		return false
	if _local_player.current_state == PlayerController.MoveState.MANTLE or _local_player.current_state == PlayerController.MoveState.DODGE_ROLL:
		return false
	if slot_index < 0 or slot_index >= _last_local_snap.skill_cooldowns.size():
		return false
	var cd_rem: float = float(_last_local_snap.skill_cooldowns[slot_index])
	if cd_rem > SKILL_BUFFER_LEAD_SEC:
		return false
	var casting_now: bool = _last_local_snap.cast_progress > 0.001 and _last_local_snap.channel_label.begins_with("Casting")
	if casting_now and not (slot_index == 1 and _last_local_snap.class_id == "wizard"):
		return false
	return true


func play_combat_events(events: Array) -> void:
	if is_instance_valid(_vfx_layer):
		_vfx_layer.push_events(events, true)

	var listener_pos: Vector2 = get_local_player_position()
	for ev_val: Variant in events:
		var ev: Array = ev_val as Array
		if ev.size() < 6:
			continue
		var kind: String = str(ev[0])
		var world_pos: Vector2 = Vector2(float(ev[1]), float(ev[2]))

		if kind == "melee_arc":
			var box_w: float = float(ev[4])
			var dir_x: int = int(roundf(float(ev[6]))) if ev.size() >= 7 else 1
			var is_heavy: bool = ev.size() >= 8 and int(ev[7]) != 0
			var actor_peer: int = int(ev[8]) if ev.size() >= 9 else 0
			var sfx_id: String = str(ev[9]) if ev.size() >= 10 else "sword_swing"
			var wtype_ev: int = int(ev[10]) if ev.size() >= 11 else (int(ItemConfig.WeaponType.NUNCHUCKS) if sfx_id == "nunchuck_swing" else 0)
			var cstep_ev: int = int(ev[11]) if ev.size() >= 12 else 0
			var is_dw_ev: bool = ev.size() >= 13 and int(ev[12]) != 0
			_trigger_player_melee_lunge(actor_peer, dir_x, is_heavy)
			if is_instance_valid(_vfx_layer):
				var actor_vis: PlayerVisuals = _resolve_actor_visuals(actor_peer)
				var shoulder_pivot: Vector2 = _resolve_actor_shoulder_pivot(actor_peer, world_pos, box_w, dir_x)
				var feet_anchor: Vector2 = shoulder_pivot + Vector2(0.0, 24.0)
				_vfx_layer.spawn_melee_slash(shoulder_pivot, box_w, float(dir_x), Color.hex(int(ev[3])), is_heavy, wtype_ev, cstep_ev, is_dw_ev, feet_anchor, actor_vis)
			if _audio_manager != null and not sfx_id.is_empty():
				_audio_manager.play_sfx(sfx_id, world_pos, listener_pos, actor_peer == _local_peer_id)

		elif kind == "proj_launch":
			var v_kind_l: int = int(ev[4])
			var aim_l: Vector2 = Vector2(float(ev[5]), float(ev[6])) if ev.size() >= 7 else Vector2.RIGHT
			var actor_peer_l: int = int(ev[7]) if ev.size() >= 8 else 0
			var launch_sfx: String = str(ev[8]) if ev.size() >= 9 else ""
			var is_heavy_l: bool = ev.size() >= 10 and int(ev[9]) != 0
			var actor_vis_l: PlayerVisuals = _resolve_actor_visuals(actor_peer_l)
			var fallback_face: int = _local_player.facing if (actor_peer_l == _local_peer_id and is_instance_valid(_local_player)) else (actor_vis_l._facing if is_instance_valid(actor_vis_l) else 1)
			var dir_x_l: int = (1 if aim_l.x >= 0.0 else -1) if absf(aim_l.x) > 0.05 else fallback_face
			_trigger_player_ranged_release(actor_peer_l, dir_x_l, is_heavy_l)
			if is_instance_valid(_vfx_layer):
				_vfx_layer.spawn_proj_muzzle_flash(world_pos, aim_l, v_kind_l, Color.hex(int(ev[3])), actor_vis_l)
			if _audio_manager != null and not launch_sfx.is_empty():
				_audio_manager.play_sfx(launch_sfx, world_pos, listener_pos, actor_peer_l == _local_peer_id)

		elif kind == "proj_impact":
			var v_kind_i: int = int(ev[4])
			var vdir_i: Vector2 = Vector2(float(ev[5]), float(ev[6])) if ev.size() >= 7 else Vector2.RIGHT
			var is_wall_i: bool = ev.size() >= 8 and int(ev[7]) != 0
			var owner_peer_i: int = int(ev[8]) if ev.size() >= 9 else 0
			var impact_sfx_i: String = str(ev[9]) if ev.size() >= 10 else ""
			if is_instance_valid(_vfx_layer):
				_vfx_layer.spawn_proj_impact_burst(world_pos, vdir_i, v_kind_i, Color.hex(int(ev[3])), is_wall_i)
			if _audio_manager != null and not impact_sfx_i.is_empty():
				_audio_manager.play_sfx(impact_sfx_i, world_pos, listener_pos, owner_peer_i == _local_peer_id)
			if v_kind_i == ProjectileBody.VisualKind.PYROCLASM_FIREBALL and not _bot_enabled and is_instance_valid(_camera) and listener_pos.distance_to(world_pos) <= 520.0:
				_camera.add_trauma(0.24, Vector2(vdir_i.x, -0.35))

		elif kind == "hit_impact":
			var dir_x: float = float(ev[4])
			var is_heavy: bool = int(ev[5]) != 0
			var target_kind: int = int(ev[6]) if ev.size() >= 7 else 0
			var target_id: int = int(ev[7]) if ev.size() >= 8 else 0
			var actor_peer: int = int(ev[8]) if ev.size() >= 9 else 0
			var sfx_id: String = str(ev[9]) if ev.size() >= 10 else ""
			var wtype_hit: int = int(ev[10]) if ev.size() >= 11 else 0

			if target_kind == 1 and _enemy_proxies.has(target_id):
				var eproxy: EnemyProxy = _enemy_proxies[target_id] as EnemyProxy
				if is_instance_valid(eproxy):
					eproxy.trigger_hit_flash(is_heavy, dir_x)
			elif target_kind == 2:
				_trigger_player_hit_flash(target_id, is_heavy, dir_x)

			var involves_local: bool = (actor_peer == _local_peer_id) or (target_kind == 2 and target_id == _local_peer_id)
			if involves_local and not _bot_enabled and is_instance_valid(_camera):
				var trauma: float = 0.36 if is_heavy else 0.14
				_camera.add_trauma(trauma, Vector2(dir_x, -0.25))
				# Guardrail: Subtle 1-2 px micro-camera nudge strictly on local player's landed heavy 2H hits.
				if actor_peer == _local_peer_id and (wtype_hit == int(ItemConfig.WeaponType.STAFF_2H) or wtype_hit == int(ItemConfig.WeaponType.GREATSWORD_2H)):
					_camera.add_hit_nudge(dir_x, 2.0 if wtype_hit == int(ItemConfig.WeaponType.GREATSWORD_2H) else 1.5)
			if _audio_manager != null and not sfx_id.is_empty():
				_audio_manager.play_sfx(sfx_id, world_pos, listener_pos, involves_local)

		elif kind == "shield_block_hit":
			var dir_x: float = float(ev[4])
			var is_heavy: bool = int(ev[5]) != 0
			var defender_peer: int = int(ev[6]) if ev.size() >= 7 else 0
			var sfx_id: String = str(ev[7]) if ev.size() >= 8 else "shield_clang"
			_trigger_player_block_flash(defender_peer, is_heavy)
			var is_local_def: bool = (defender_peer == _local_peer_id)
			if is_local_def and is_instance_valid(_camera):
				_camera.add_trauma(0.40 if is_heavy else 0.18, Vector2(-dir_x, 0.0))
			if _audio_manager != null and not sfx_id.is_empty():
				_audio_manager.play_sfx(sfx_id, world_pos, listener_pos, is_local_def, 1.5 if is_heavy else 0.0)

		elif kind == "block_start" or kind == "aoe_ring" or kind == "blink_flash" or kind == "tether":
			var actor_peer: int = int(ev[6]) if ev.size() >= 7 else 0
			var sfx_id: String = str(ev[7]) if ev.size() >= 8 else ""
			if actor_peer > 0 and (kind == "aoe_ring" or kind == "tether"):
				_trigger_player_attack_anim(actor_peer)
			if kind == "blink_flash" and actor_peer == _local_peer_id:
				_trigger_local_afterimage_burst(3, Color(0.45, 0.88, 1.0, 0.60))
			if _audio_manager != null and not sfx_id.is_empty():
				var is_local: bool = (actor_peer == _local_peer_id or actor_peer == 0)
				_audio_manager.play_sfx(sfx_id, world_pos, listener_pos, is_local, 0.0, sfx_id == "boss_roar")
				if sfx_id == "golem_slam" and is_instance_valid(_camera) and listener_pos.distance_to(world_pos) <= 520.0:
					_camera.add_trauma(0.24, Vector2(0.0, 1.0))
					if is_instance_valid(_vfx_layer):
						_vfx_layer.spawn_directional_puff_burst(world_pos, 1.0, 6, 48.0, 110.0, -48.0, -8.0, Color(0.68, 0.72, 0.64, 0.88))
						_vfx_layer.spawn_directional_puff_burst(world_pos, -1.0, 6, 48.0, 110.0, -48.0, -8.0, Color(0.68, 0.72, 0.64, 0.88))

		elif kind == "sfx":
			var actor_peer: int = int(roundf(float(ev[4])))
			var sfx_id: String = str(ev[6]) if ev.size() >= 7 else ""
			if actor_peer > 0 and (sfx_id == "arcane_zap" or sfx_id == "bow_shot" or sfx_id == "hunting_shot" or sfx_id == "spirit_bolt" or sfx_id == "spirit_cast" or sfx_id == "curse_cast" or sfx_id == "soul_siphon" or sfx_id == "pyro_cast" or sfx_id == "pyroclasm_boom"):
				_trigger_player_attack_anim(actor_peer)
			if _audio_manager != null and not sfx_id.is_empty():
				var is_local: bool = (actor_peer == _local_peer_id or actor_peer == 0)
				_audio_manager.play_sfx(sfx_id, world_pos, listener_pos, is_local, 0.0, sfx_id == "boss_roar")
				if sfx_id == "golem_slam" and is_instance_valid(_camera) and listener_pos.distance_to(world_pos) <= 520.0:
					_camera.add_trauma(0.24, Vector2(0.0, 1.0))
					if is_instance_valid(_vfx_layer):
						_vfx_layer.spawn_directional_puff_burst(world_pos, 1.0, 6, 48.0, 110.0, -48.0, -8.0, Color(0.68, 0.72, 0.64, 0.88))
						_vfx_layer.spawn_directional_puff_burst(world_pos, -1.0, 6, 48.0, 110.0, -48.0, -8.0, Color(0.68, 0.72, 0.64, 0.88))

		elif kind == "bomb_explosion":
			var blast_r: float = float(ev[4]) if ev.size() >= 5 else 84.0
			var actor_peer_b: int = int(ev[6]) if ev.size() >= 7 else 0
			var sfx_b: String = str(ev[7]) if ev.size() >= 8 else "bomb_pop"
			if is_instance_valid(_vfx_layer):
				_vfx_layer.spawn_bomb_explosion(world_pos, blast_r, Color.hex(int(ev[3])))
			if _audio_manager != null and not sfx_b.is_empty():
				_audio_manager.play_sfx(sfx_b, world_pos, listener_pos, actor_peer_b == _local_peer_id)
			if not _bot_enabled and is_instance_valid(_camera) and listener_pos.distance_to(world_pos) <= 520.0:
				_camera.add_trauma(0.32, Vector2(0.0, -0.75))

		elif kind == "gadget_toss":
			var end_p: Vector2 = Vector2(float(ev[4]), float(ev[5])) if ev.size() >= 6 else world_pos
			if is_instance_valid(_vfx_layer):
				_vfx_layer.spawn_gadget_toss_arc(world_pos, end_p, Color.hex(int(ev[3])))

		elif kind == "gadget_throw":
			var actor_peer_gt: int = int(ev[4]) if ev.size() >= 5 else 0
			var dir_x_gt: int = int(roundf(float(ev[5]))) if ev.size() >= 6 else 1
			if actor_peer_gt > 0:
				_trigger_player_ranged_release(actor_peer_gt, 1 if dir_x_gt >= 0 else -1, false)

		elif kind == "tremor_hit":
			var trauma: float = float(ev[4])
			if is_instance_valid(_camera) and listener_pos.distance_to(world_pos) <= 720.0:
				_camera.add_trauma(trauma, Vector2(0.0, 1.0))


func _resolve_actor_visuals(peer_id: int) -> PlayerVisuals:
	if peer_id == _local_peer_id and is_instance_valid(_local_visuals):
		return _local_visuals
	if peer_id > 0 and _remote_proxies.has(peer_id):
		var rproxy: RemotePlayerProxy = _remote_proxies[peer_id] as RemotePlayerProxy
		if is_instance_valid(rproxy):
			return rproxy.get_player_visuals()
	return null


func _resolve_actor_shoulder_pivot(peer_id: int, fallback_center: Vector2, box_w: float, dir_x: int) -> Vector2:
	var vis: PlayerVisuals = _resolve_actor_visuals(peer_id)
	if vis != null and is_instance_valid(vis):
		return vis.get_rendered_shoulder_pivot()
	if peer_id == _local_peer_id and is_instance_valid(_local_player):
		return _local_player.get_interpolated_global_position() + Vector2(0.0, -24.0)
	if peer_id > 0 and _remote_proxies.has(peer_id):
		var rproxy: RemotePlayerProxy = _remote_proxies[peer_id] as RemotePlayerProxy
		if is_instance_valid(rproxy):
			return rproxy.global_position + Vector2(0.0, -24.0)
	return fallback_center - Vector2(float(dir_x) * (box_w * 0.5 + 4.0), 2.0)


func _trigger_player_melee_lunge(peer_id: int, dir_x: int, is_heavy: bool) -> void:
	if peer_id == _local_peer_id and is_instance_valid(_local_player):
		var visuals_node: Node = _local_player.get_node_or_null("Visuals")
		if visuals_node is PlayerVisuals:
			var pvis: PlayerVisuals = visuals_node as PlayerVisuals
			var lock_dur: float = clampf(pvis.get_attack_anim_duration() * 0.65, PlayerController.ATTACK_FACING_LOCK_MIN_SEC, PlayerController.ATTACK_FACING_LOCK_MAX_SEC)
			_local_player.lock_attack_facing(dir_x, lock_dur)
			pvis.trigger_melee_lunge(dir_x, is_heavy)
	elif _remote_proxies.has(peer_id):
		var rproxy: RemotePlayerProxy = _remote_proxies[peer_id] as RemotePlayerProxy
		if is_instance_valid(rproxy):
			rproxy.trigger_melee_lunge(dir_x, is_heavy)


func _trigger_player_ranged_release(peer_id: int, dir_x: int, is_heavy: bool) -> void:
	if peer_id == _local_peer_id and is_instance_valid(_local_player):
		var visuals_node: Node = _local_player.get_node_or_null("Visuals")
		if visuals_node is PlayerVisuals:
			var pvis: PlayerVisuals = visuals_node as PlayerVisuals
			var lock_dur: float = clampf(pvis.get_attack_anim_duration() * 0.62, PlayerController.ATTACK_FACING_LOCK_MIN_SEC, 0.20)
			_local_player.lock_attack_facing(dir_x, lock_dur)
			pvis.trigger_ranged_release(dir_x, is_heavy)
	elif _remote_proxies.has(peer_id):
		var rproxy: RemotePlayerProxy = _remote_proxies[peer_id] as RemotePlayerProxy
		if is_instance_valid(rproxy):
			rproxy.trigger_ranged_release(dir_x, is_heavy)


func _trigger_player_attack_anim(peer_id: int) -> void:
	if peer_id == _local_peer_id and is_instance_valid(_local_player):
		var visuals_node: Node = _local_player.get_node_or_null("Visuals")
		if visuals_node is PlayerVisuals:
			(visuals_node as PlayerVisuals).trigger_attack_anim()
	elif _remote_proxies.has(peer_id):
		var rproxy: RemotePlayerProxy = _remote_proxies[peer_id] as RemotePlayerProxy
		if is_instance_valid(rproxy):
			rproxy.trigger_attack_anim()


func _trigger_player_hit_flash(peer_id: int, is_heavy: bool, dir_x: float) -> void:
	if peer_id == _local_peer_id and is_instance_valid(_local_player):
		var visuals_node: Node = _local_player.get_node_or_null("Visuals")
		if visuals_node is PlayerVisuals:
			(visuals_node as PlayerVisuals).trigger_hit_flash(is_heavy, dir_x)
	elif _remote_proxies.has(peer_id):
		var rproxy: RemotePlayerProxy = _remote_proxies[peer_id] as RemotePlayerProxy
		if is_instance_valid(rproxy):
			rproxy.trigger_hit_flash(is_heavy, dir_x)


func _trigger_player_block_flash(peer_id: int, is_heavy: bool) -> void:
	if peer_id == _local_peer_id and is_instance_valid(_local_player):
		var visuals_node: Node = _local_player.get_node_or_null("Visuals")
		if visuals_node is PlayerVisuals:
			(visuals_node as PlayerVisuals).trigger_block_flash(is_heavy)
	elif _remote_proxies.has(peer_id):
		var rproxy: RemotePlayerProxy = _remote_proxies[peer_id] as RemotePlayerProxy
		if is_instance_valid(rproxy):
			rproxy.trigger_block_flash(is_heavy)


func _on_enemy_windup_started(world_pos: Vector2, is_boss_mob: bool, telegraph_kind: int) -> void:
	var listener_pos: Vector2 = get_local_player_position()
	if is_boss_mob and (telegraph_kind == 3 or telegraph_kind == 4):
		if _audio_manager != null:
			_audio_manager.play_sfx("boss_roar", world_pos, listener_pos, true, 1.0, true)
		if is_instance_valid(_camera) and listener_pos.distance_to(world_pos) <= 780.0:
			_camera.add_trauma(0.36 if telegraph_kind == 4 else 0.24, Vector2(0.0, -0.6))
		return
	if _audio_manager == null:
		return
	_audio_manager.play_sfx("enemy_telegraph", world_pos, listener_pos, is_boss_mob, 1.0 if is_boss_mob else -1.5, is_boss_mob)


func _on_enemy_recovery_started(world_pos: Vector2, mob_id: String, facing_dir: int, was_venom_spit: bool) -> void:
	var listener_pos: Vector2 = get_local_player_position()
	var dir_f: float = 1.0 if facing_dir >= 0 else -1.0
	var is_boar: bool = (mob_id == "tunnel_boar")
	var is_spider: bool = (mob_id == "cave_spider")
	var is_bat: bool = (mob_id == "cavern_bat")
	var is_scorpion: bool = (mob_id == "shale_scorpion")
	var is_viper: bool = (mob_id == "obsidian_viper")
	var is_beetle: bool = (mob_id == "sporeback_beetle")
	var is_golem: bool = (mob_id == "fungal_golem")
	if is_boar:
		if is_instance_valid(_vfx_layer):
			var snout_pos: Vector2 = world_pos + Vector2(dir_f * 18.0, -14.0)
			_vfx_layer.spawn_directional_puff_burst(snout_pos, dir_f, 5, 36.0, 82.0, -24.0, 14.0, Color(0.88, 0.90, 0.95, 0.86))
		if _audio_manager != null:
			_audio_manager.play_sfx("boar_snort", world_pos, listener_pos, false, -2.5)
	elif is_spider:
		if is_instance_valid(_vfx_layer):
			var fang_pos: Vector2 = world_pos + Vector2(dir_f * 14.0, -10.0)
			var mist_col: Color = Color(0.56, 0.98, 0.42, 0.88) if was_venom_spit else Color(0.72, 0.96, 0.62, 0.82)
			_vfx_layer.spawn_directional_puff_burst(fang_pos, dir_f, 5, 28.0, 70.0, -30.0, 8.0, mist_col)
		if _audio_manager != null:
			_audio_manager.play_sfx("spider_hiss", world_pos, listener_pos, false, -3.0)
	elif is_bat:
		if is_instance_valid(_vfx_layer):
			var wing_pos: Vector2 = world_pos + Vector2(0.0, -12.0)
			_vfx_layer.spawn_directional_puff_burst(wing_pos, dir_f, 4, 24.0, 62.0, 10.0, 34.0, Color(0.78, 0.76, 0.82, 0.78))
			_vfx_layer.spawn_directional_puff_burst(wing_pos, -dir_f, 4, 24.0, 62.0, 10.0, 34.0, Color(0.78, 0.76, 0.82, 0.78))
		if _audio_manager != null:
			_audio_manager.play_sfx("bat_screech", world_pos, listener_pos, false, -3.0)
	elif is_scorpion:
		if is_instance_valid(_vfx_layer):
			var tail_pos: Vector2 = world_pos + Vector2(dir_f * 18.0, -16.0)
			_vfx_layer.spawn_directional_puff_burst(tail_pos, dir_f, 6, 30.0, 74.0, -34.0, 6.0, Color(0.68, 0.98, 0.56, 0.84))
		if _audio_manager != null:
			_audio_manager.play_sfx("scorpion_chitter", world_pos, listener_pos, false, -2.5)
	elif is_viper:
		if is_instance_valid(_vfx_layer):
			var fang_pos_v: Vector2 = world_pos + Vector2(dir_f * 18.0, -14.0)
			_vfx_layer.spawn_directional_puff_burst(fang_pos_v, dir_f, 6, 32.0, 78.0, -28.0, 8.0, Color(0.84, 0.58, 1.0, 0.86))
		if _audio_manager != null:
			_audio_manager.play_sfx("viper_hiss", world_pos, listener_pos, false, -2.5)
	elif is_beetle:
		if is_instance_valid(_vfx_layer):
			var cap_pos: Vector2 = world_pos + Vector2(0.0, -24.0)
			_vfx_layer.spawn_directional_puff_burst(cap_pos, 1.0, 5, 22.0, 56.0, -44.0, -10.0, Color(0.38, 0.98, 0.84, 0.86))
			_vfx_layer.spawn_directional_puff_burst(cap_pos, -1.0, 5, 22.0, 56.0, -44.0, -10.0, Color(1.0, 0.72, 0.34, 0.82))
	elif is_golem:
		if is_instance_valid(_vfx_layer):
			var sh_pos: Vector2 = world_pos + Vector2(0.0, -34.0)
			_vfx_layer.spawn_directional_puff_burst(sh_pos, 1.0, 5, 24.0, 58.0, -32.0, 10.0, Color(0.56, 0.92, 0.68, 0.82))
			_vfx_layer.spawn_directional_puff_burst(sh_pos, -1.0, 5, 24.0, 58.0, -32.0, 10.0, Color(0.72, 0.74, 0.72, 0.84))


func _reconcile_local_player(snap: PlayerSnapshot, fixed_delta: float) -> void:
	_local_player.in_combat = snap.in_combat
	_local_player.is_ghost = snap.is_ghost
	if snap.is_stealthed and not _was_local_stealthed and not snap.is_ghost:
		_trigger_local_afterimage_burst(3, Color(0.66, 0.44, 1.0, 0.58))
	_was_local_stealthed = snap.is_stealthed
	if snap.is_ghost:
		_clear_skill_buffer()
	var pvis: PlayerVisuals = _local_visuals
	if is_instance_valid(pvis):
		pvis.set_blocking_visual(snap.is_blocking)
		pvis.set_ghost_visual(snap.is_ghost)
		pvis.set_shield_visual(snap.shield_hp > 0.0)
		pvis.set_chi_visual(snap.chi_empowered)
		pvis.set_stealth_visual(snap.is_stealthed, true)
		pvis.set_cast_progress(snap.cast_progress, snap.channel_label.begins_with("Casting"))
		pvis.set_activity_state(snap.activity_kind, snap.activity_tool_tier)
		pvis.apply_race(snap.race_id)
		pvis.apply_equipped_visuals(snap.equipped_item_ids)

	var has_predicted_at_ack: bool = _predicted_positions.has(snap.ack_seq)
	var predicted_at_ack: Vector2 = _local_player.global_position
	if has_predicted_at_ack:
		predicted_at_ack = _predicted_positions[snap.ack_seq] as Vector2

	while not _pending_inputs.is_empty() and _pending_inputs[0].seq <= snap.ack_seq:
		var acked: PlayerInputFrame = _pending_inputs.pop_front() as PlayerInputFrame
		_predicted_positions.erase(acked.seq)

	var epoch_changed: bool = _last_displacement_epoch >= 0 and snap.displacement_epoch != _last_displacement_epoch
	if _last_displacement_epoch < 0:
		_last_displacement_epoch = snap.displacement_epoch

	if epoch_changed:
		_last_displacement_epoch = snap.displacement_epoch
		_local_player.apply_authoritative_state(snap, true)
		for frame: PlayerInputFrame in _pending_inputs:
			_local_player.replay_input_frame(frame, fixed_delta)
			_predicted_positions[frame.seq] = _local_player.global_position
		_local_player.sync_physics_interpolation_snap()
		if DevDebugOverlay.perf_spike_logging_enabled:
			DevDebugOverlay.record_reconciled()
		return

	var pos_error: float = predicted_at_ack.distance_to(snap.position)
	var state_mismatch: bool = _pending_inputs.is_empty() and int(_local_player.current_state) != snap.state

	if pos_error <= RECONCILE_POS_TOLERANCE and not state_mismatch:
		# Fix Bug #3: Sync authoritative stationary facing snaps (e.g. standing turnaround attack) even with 0 pos error,
		# without overriding a fresh local active facing lock from a newer unacknowledged swing!
		if _pending_inputs.is_empty() and not _local_player.is_attack_facing_locked() and (snap.facing == 1 or snap.facing == -1) and snap.facing != _local_player.facing:
			_local_player.set_facing_direct(snap.facing)
		return

	var pre_reconcile_pos: Vector2 = _local_player.global_position
	var saved_prev_pos: Vector2 = _local_player.get_prev_physics_pos()

	_local_player.apply_authoritative_state(snap, pos_error > 64.0)
	for frame: PlayerInputFrame in _pending_inputs:
		if frame.skill_slot_pressed >= 0 and not _is_ghost and not frame.dodge_just_pressed and absf(frame.aim_dir.x) > 0.05:
			var r_dir: int = 1 if frame.aim_dir.x > 0.0 else -1
			var is_def_rmb_r: bool = frame.skill_slot_pressed == 1 and _last_local_snap != null and (_last_local_snap.class_id == "knight" or _last_local_snap.class_id == "wizard" or _last_local_snap.class_id == "bandit" or _last_local_snap.class_id == "trapper")
			if is_def_rmb_r:
				_local_player.clear_attack_facing_lock()
				_local_player.set_facing_direct(r_dir)
			else:
				_local_player.lock_attack_facing(r_dir, PlayerController.ATTACK_FACING_LOCK_MIN_SEC)
		_local_player.replay_input_frame(frame, fixed_delta)
		_predicted_positions[frame.seq] = _local_player.global_position

	if DevDebugOverlay.perf_spike_logging_enabled:
		DevDebugOverlay.record_reconciled()

	var visual_delta: Vector2 = pre_reconcile_pos - _local_player.global_position
	if visual_delta.length() >= 64.0:
		_local_player.sync_physics_interpolation_snap()
	else:
		# Guardrail: Preserve smooth physics interpolation across minor reconciliation replays.
		_local_player.set_prev_physics_pos(saved_prev_pos)
		if visual_delta.length() > 0.5 and is_instance_valid(pvis):
			pvis.add_reconciliation_offset(visual_delta)


func _update_remote_peer(snap: PlayerSnapshot) -> void:
	var in_party: bool = _party_member_ids.has(snap.peer_id)
	if _remote_proxies.has(snap.peer_id):
		var proxy: RemotePlayerProxy = _remote_proxies[snap.peer_id] as RemotePlayerProxy
		if is_instance_valid(proxy):
			proxy.set_party_member(in_party)
			proxy.push_snapshot(snap)
			return

	var new_proxy: RemotePlayerProxy = REMOTE_PROXY_SCENE.instantiate() as RemotePlayerProxy
	new_proxy.name = "RemotePeer_%d" % snap.peer_id
	_current_floor.get_entities_container().add_child(new_proxy)
	new_proxy.configure(snap.peer_id, snap, in_party)
	if _current_atmosphere != null:
		new_proxy.enable_lantern(_current_atmosphere, not _bot_enabled)
	new_proxy.movement_feedback.connect(_on_remote_movement_feedback)
	_remote_proxies[snap.peer_id] = new_proxy


func _sync_enemies(enemy_packets: Array) -> EnemySnapshot:
	var seen_mobs: Dictionary = {}
	var active_boss: EnemySnapshot = null
	if _suppress_dissolve_ticks > 0:
		_suppress_dissolve_ticks -= 1
	for pkt_val: Variant in enemy_packets:
		var snap: EnemySnapshot = EnemySnapshot.from_packet(pkt_val as Array)
		if snap.mob_uid <= 0:
			continue
		seen_mobs[snap.mob_uid] = true
		if snap.is_boss and snap.hp > 0.0 and active_boss == null:
			active_boss = snap
			_last_boss_pos = snap.position
		if _enemy_proxies.has(snap.mob_uid):
			var existing: EnemyProxy = _enemy_proxies[snap.mob_uid] as EnemyProxy
			if is_instance_valid(existing):
				existing.apply_snapshot(snap)
				continue
		var proxy: EnemyProxy = ENEMY_PROXY_SCENE.instantiate() as EnemyProxy
		proxy.name = "EnemyProxy_%d" % snap.mob_uid
		_current_floor.get_entities_container().add_child(proxy)
		proxy.windup_started.connect(_on_enemy_windup_started)
		proxy.recovery_started.connect(_on_enemy_recovery_started)
		proxy.configure(snap, _local_peer_id, _cached_local_level)
		_enemy_proxies[snap.mob_uid] = proxy

	var dead_mobs: Array[int] = []
	for uid_val: Variant in _enemy_proxies.keys():
		var uid: int = int(uid_val)
		if not seen_mobs.has(uid):
			dead_mobs.append(uid)
	var listener_pos: Vector2 = get_local_player_position()
	for uid: int in dead_mobs:
		var proxy: EnemyProxy = _enemy_proxies[uid] as EnemyProxy
		_enemy_proxies.erase(uid)
		if not is_instance_valid(proxy):
			continue
		# Guardrail: Trigger defeat dissolve strictly on true in-zone combat kills (never phase swap/zone exit/corpse release).
		if _suppress_dissolve_ticks <= 0 and proxy.was_damaged_in_combat():
			if proxy.is_boss:
				proxy.start_defeat_dissolve(true)
			else:
				var dpos: Vector2 = proxy.global_position
				var dcol: Color = proxy.get_dissolve_accent_color()
				proxy.start_defeat_dissolve(false)
				if is_instance_valid(_vfx_layer):
					_vfx_layer.spawn_defeat_burst(dpos, false, dcol)
				if _audio_manager != null:
					_audio_manager.play_sfx("enemy_dissolve", dpos, listener_pos, false, -1.0)
		else:
			proxy.queue_free()
	return active_boss


func _sync_projectiles(proj_packets: Array) -> void:
	var seen_projs: Dictionary = {}
	for pkt_val: Variant in proj_packets:
		var snap: ProjectileSnapshot = ProjectileSnapshot.from_packet(pkt_val as Array)
		if snap.proj_uid <= 0:
			continue
		seen_projs[snap.proj_uid] = true
		if _projectile_proxies.has(snap.proj_uid):
			var existing: ProjectileProxy = _projectile_proxies[snap.proj_uid] as ProjectileProxy
			if is_instance_valid(existing):
				existing.apply_snapshot(snap)
				continue
		var proxy: ProjectileProxy = ProjectileProxy.new()
		proxy.name = "ProjProxy_%d" % snap.proj_uid
		_current_floor.get_entities_container().add_child(proxy)
		proxy.configure(snap, _vfx_layer, _bot_enabled)
		_projectile_proxies[snap.proj_uid] = proxy

	var gone_projs: Array[int] = []
	for uid_val: Variant in _projectile_proxies.keys():
		var uid: int = int(uid_val)
		if not seen_projs.has(uid):
			gone_projs.append(uid)
	for uid: int in gone_projs:
		var proxy: ProjectileProxy = _projectile_proxies[uid] as ProjectileProxy
		_projectile_proxies.erase(uid)
		if is_instance_valid(proxy):
			proxy.queue_free()


func _sync_traps(trap_packets: Array) -> void:
	var seen_traps: Dictionary = {}
	for pkt_val: Variant in trap_packets:
		var snap: TrapSnapshot = TrapSnapshot.from_packet(pkt_val as Array)
		if snap.trap_uid <= 0:
			continue
		seen_traps[snap.trap_uid] = true
		if _trap_proxies.has(snap.trap_uid):
			var existing: TrapProxy = _trap_proxies[snap.trap_uid] as TrapProxy
			if is_instance_valid(existing):
				existing.apply_snapshot(snap)
				continue
		var proxy: TrapProxy = TrapProxy.new()
		proxy.name = "TrapProxy_%d" % snap.trap_uid
		_current_floor.get_entities_container().add_child(proxy)
		proxy.configure(snap)
		_trap_proxies[snap.trap_uid] = proxy

	var gone_traps: Array[int] = []
	for uid_val: Variant in _trap_proxies.keys():
		var uid: int = int(uid_val)
		if not seen_traps.has(uid):
			gone_traps.append(uid)
	for uid: int in gone_traps:
		var proxy: TrapProxy = _trap_proxies[uid] as TrapProxy
		_trap_proxies.erase(uid)
		if is_instance_valid(proxy):
			proxy.queue_free()


func set_npc_quest_markers(markers: Dictionary) -> void:
	_cached_npc_markers = markers.duplicate()
	_apply_cached_npc_markers()


func _apply_cached_npc_markers() -> void:
	if not is_instance_valid(_current_floor):
		return
	for qnpc: QuestNpc in _current_floor.get_quest_npcs():
		qnpc.set_quest_marker_state(str(_cached_npc_markers.get(qnpc.get_npc_id(), "")))
	for vendor: VendorNpc in _current_floor.get_vendors():
		vendor.set_quest_marker_state(str(_cached_npc_markers.get(vendor.get_npc_id(), "")))
	for bank: BankNpc in _current_floor.get_banks():
		bank.set_quest_marker_state(str(_cached_npc_markers.get(bank.get_npc_id(), "")))


func _compute_proximity_alpha(dist: float) -> float:
	if dist >= NAMEPLATE_FADE_OUT_DIST:
		return 0.0
	if dist <= NAMEPLATE_FULL_DIST:
		return 1.0
	return (NAMEPLATE_FADE_OUT_DIST - dist) / (NAMEPLATE_FADE_OUT_DIST - NAMEPLATE_FULL_DIST)


func _compute_enemy_nameplate_alpha(dist: float) -> float:
	if dist >= ENEMY_NAMEPLATE_FADE_OUT_DIST:
		return 0.0
	if dist <= ENEMY_NAMEPLATE_FULL_DIST:
		return 1.0
	return (ENEMY_NAMEPLATE_FADE_OUT_DIST - dist) / (ENEMY_NAMEPLATE_FADE_OUT_DIST - ENEMY_NAMEPLATE_FULL_DIST)


func _update_world_prompts(delta: float = 0.016) -> void:
	if not is_instance_valid(_current_floor) or not is_instance_valid(_local_player):
		return

	var feet_pos: Vector2 = _local_player.global_position
	var skip_visual_nameplates: bool = (DisplayServer.get_name() == "headless" or _bot_enabled)

	# Ghosts see Corpse reclaim prompt and NEVER see Portal, NPC, Landmark, or Cache prompts.
	if is_instance_valid(_corpse_marker):
		_corpse_marker.update_proximity(feet_pos)

	# Resolve single closest valid [E] interactable so overlapping prompts never compete.
	var closest_e: Dictionary = {}
	if not _is_ghost:
		closest_e = _current_floor.find_closest_interactable(feet_pos, _current_layer_id)
	var closest_e_node: Node2D = closest_e.get("node", null) as Node2D
	var closest_e_dist: float = float(closest_e.get("dist", INF)) if not closest_e.is_empty() else INF
	if not _is_ghost:
		for cproxy: SkinnableCorpseProxy in _skinnable_corpse_pool:
			if is_instance_valid(cproxy) and cproxy.is_position_in_range(feet_pos):
				var cd: float = feet_pos.distance_to(cproxy.global_position)
				if cd < closest_e_dist:
					closest_e_dist = cd
					closest_e_node = cproxy

	# Emit nearby crafting station IDs ONLY when changed (strict 2D check).
	var new_stations: PackedStringArray = PackedStringArray() if _is_ghost else _current_floor.find_nearby_station_ids(feet_pos)
	if new_stations != _cached_nearby_stations:
		_cached_nearby_stations = new_stations
		nearby_stations_changed.emit(_cached_nearby_stations)

	var cam_x: Vector2 = _get_camera_world_x_bounds()
	if not skip_visual_nameplates and is_instance_valid(_local_visuals):
		_local_visuals.clamp_speech_bubble_to_camera(cam_x.x, cam_x.y)

	# Track panel auto-close proximity for NPCs & Landmarks (runs even on bots/headless safely).
	var near_any_landmark: bool = false
	for lm: LoreLandmark in _current_floor.get_lore_landmarks():
		if not _is_ghost and feet_pos.distance_to(lm.global_position) <= VENDOR_AUTO_CLOSE_RADIUS:
			near_any_landmark = true

	var near_any_vendor: bool = false
	for vendor: VendorNpc in _current_floor.get_vendors():
		if not _is_ghost and feet_pos.distance_to(vendor.global_position) <= VENDOR_AUTO_CLOSE_RADIUS:
			near_any_vendor = true
	if _was_near_vendor and not near_any_vendor:
		vendor_range_exited.emit()
	_was_near_vendor = near_any_vendor

	var near_any_bank: bool = false
	for bank: BankNpc in _current_floor.get_banks():
		if not _is_ghost and feet_pos.distance_to(bank.global_position) <= BANK_AUTO_CLOSE_RADIUS:
			near_any_bank = true
	if _was_near_bank and not near_any_bank:
		bank_range_exited.emit()
	_was_near_bank = near_any_bank

	var near_any_quest_npc: bool = false
	for qnpc: QuestNpc in _current_floor.get_quest_npcs():
		if not _is_ghost and feet_pos.distance_to(qnpc.global_position) <= VENDOR_AUTO_CLOSE_RADIUS:
			near_any_quest_npc = true

	var near_any_npc: bool = near_any_vendor or near_any_bank or near_any_quest_npc or near_any_landmark
	if _was_near_any_npc and not near_any_npc:
		npc_dialogue_range_exited.emit()
	_was_near_any_npc = near_any_npc

	if not skip_visual_nameplates:
		# Pass 1: Gather visible proximity candidates & hide distant interactables immediately.
		# Only a tiny handful of nodes (0–5) are within 145px at once.
		var near_nodes: Array[Node2D] = []
		var near_dists: PackedFloat32Array = PackedFloat32Array()
		var near_alphas: PackedFloat32Array = PackedFloat32Array()

		var portals: Array[ZonePortal] = _current_floor.get_portals()
		for portal: ZonePortal in portals:
			if not portal.visible:
				portal.set_nameplate_state(0.0, false)
				continue
			if _is_ghost:
				portal.set_nameplate_state(0.0, false)
				continue
			var d: float = feet_pos.distance_to(portal.global_position)
			var is_foc: bool = (portal == closest_e_node)
			var a: float = 1.0 if is_foc else _compute_proximity_alpha(d)
			if a <= 0.02:
				portal.set_nameplate_state(0.0, false)
			else:
				near_nodes.append(portal)
				near_dists.append(0.0 if is_foc else d)
				near_alphas.append(a)

		for gnode: GatheringNode in _current_floor.get_gathering_nodes():
			if _is_ghost:
				gnode.set_nameplate_state(0.0, false)
				continue
			var d: float = feet_pos.distance_to(gnode.global_position)
			var is_foc: bool = (gnode == closest_e_node)
			var a: float = 1.0 if is_foc else _compute_proximity_alpha(d)
			if a <= 0.02:
				gnode.set_nameplate_state(0.0, false)
			else:
				near_nodes.append(gnode)
				near_dists.append(0.0 if is_foc else d)
				near_alphas.append(a)

		for cache: ExplorerCache in _current_floor.get_explorer_caches():
			if _is_ghost:
				cache.set_nameplate_state(0.0, false)
				continue
			var d: float = feet_pos.distance_to(cache.global_position)
			var is_foc: bool = (cache == closest_e_node)
			var a: float = 1.0 if is_foc else _compute_proximity_alpha(d)
			if a <= 0.02:
				cache.set_nameplate_state(0.0, false)
			else:
				near_nodes.append(cache)
				near_dists.append(0.0 if is_foc else d)
				near_alphas.append(a)

		for lm: LoreLandmark in _current_floor.get_lore_landmarks():
			if _is_ghost:
				lm.set_nameplate_state(0.0, false)
				continue
			var d: float = feet_pos.distance_to(lm.global_position)
			var is_foc: bool = (lm == closest_e_node)
			var a: float = 1.0 if is_foc else _compute_proximity_alpha(d)
			if a <= 0.02:
				lm.set_nameplate_state(0.0, false)
			else:
				near_nodes.append(lm)
				near_dists.append(0.0 if is_foc else d)
				near_alphas.append(a)

		for vendor: VendorNpc in _current_floor.get_vendors():
			if _is_ghost:
				vendor.set_nameplate_state(0.0, false)
				continue
			var d: float = feet_pos.distance_to(vendor.global_position)
			var is_foc: bool = (vendor == closest_e_node)
			var a: float = 1.0 if is_foc else _compute_proximity_alpha(d)
			if a <= 0.02:
				vendor.set_nameplate_state(0.0, false)
			else:
				near_nodes.append(vendor)
				near_dists.append(0.0 if is_foc else d)
				near_alphas.append(a)

		for bank: BankNpc in _current_floor.get_banks():
			if _is_ghost:
				bank.set_nameplate_state(0.0, false)
				continue
			var d: float = feet_pos.distance_to(bank.global_position)
			var is_foc: bool = (bank == closest_e_node)
			var a: float = 1.0 if is_foc else _compute_proximity_alpha(d)
			if a <= 0.02:
				bank.set_nameplate_state(0.0, false)
			else:
				near_nodes.append(bank)
				near_dists.append(0.0 if is_foc else d)
				near_alphas.append(a)

		for qnpc: QuestNpc in _current_floor.get_quest_npcs():
			if _is_ghost:
				qnpc.set_nameplate_state(0.0, false)
				continue
			var d: float = feet_pos.distance_to(qnpc.global_position)
			var is_foc: bool = (qnpc == closest_e_node)
			var a: float = 1.0 if is_foc else _compute_proximity_alpha(d)
			if a <= 0.02:
				qnpc.set_nameplate_state(0.0, false)
			else:
				near_nodes.append(qnpc)
				near_dists.append(0.0 if is_foc else d)
				near_alphas.append(a)

		for station: CraftingStation in _current_floor.get_crafting_stations():
			if _is_ghost:
				station.set_nameplate_state(0.0, false)
				continue
			var d: float = feet_pos.distance_to(station.global_position)
			var is_foc: bool = (station == closest_e_node)
			var a: float = 1.0 if is_foc else _compute_proximity_alpha(d)
			if a <= 0.02:
				station.set_nameplate_state(0.0, false)
			else:
				near_nodes.append(station)
				near_dists.append(0.0 if is_foc else d)
				near_alphas.append(a)

		var local_is_fishing: bool = is_instance_valid(_fishing_overlay) and _fishing_overlay.is_peer_fishing(_local_peer_id)
		for fpool: FishingPool in _current_floor.get_fishing_pools():
			if _is_ghost or local_is_fishing:
				fpool.set_nameplate_state(0.0, false)
				continue
			var d: float = feet_pos.distance_to(fpool.global_position)
			var is_foc: bool = (fpool == closest_e_node)
			var a: float = 1.0 if is_foc else _compute_proximity_alpha(d)
			if a <= 0.02:
				fpool.set_nameplate_state(0.0, false)
			else:
				near_nodes.append(fpool)
				near_dists.append(0.0 if is_foc else d)
				near_alphas.append(a)

		for cproxy: SkinnableCorpseProxy in _skinnable_corpse_pool:
			if not is_instance_valid(cproxy) or not cproxy.active:
				continue
			if _is_ghost:
				cproxy.set_nameplate_state(0.0, false)
				continue
			var d: float = feet_pos.distance_to(cproxy.global_position)
			var is_foc: bool = (cproxy == closest_e_node)
			var a: float = 1.0 if is_foc else _compute_proximity_alpha(d)
			if a <= 0.02:
				cproxy.set_nameplate_state(0.0, false)
			else:
				near_nodes.append(cproxy)
				near_dists.append(0.0 if is_foc else d)
				near_alphas.append(a)

		# Pass 2: Overlap suppression in crowded hubs (closest/focused always wins cleanly).
		var count: int = near_nodes.size()
		for i: int in range(count):
			var node_i: Node2D = near_nodes[i]
			var is_foc_i: bool = (node_i == closest_e_node)
			var suppressed: bool = false
			if not is_foc_i:
				var pos_i: Vector2 = node_i.global_position
				var dist_i: float = near_dists[i]
				for j: int in range(count):
					if i == j:
						continue
					var node_j: Node2D = near_nodes[j]
					var is_foc_j: bool = (node_j == closest_e_node)
					if is_foc_j or near_dists[j] < dist_i or (is_equal_approx(near_dists[j], dist_i) and j < i):
						var pos_j: Vector2 = node_j.global_position
						if absf(pos_i.x - pos_j.x) <= NAMEPLATE_OVERLAP_DX and absf(pos_i.y - pos_j.y) <= NAMEPLATE_OVERLAP_DY:
							suppressed = true
							break
			var out_alpha: float = 0.0 if suppressed else near_alphas[i]
			node_i.call(&"set_nameplate_state", out_alpha, is_foc_i)

		# Pass 3: Strictly 1 active ambient NPC speech bubble per zone, focus-safe & camera-clamped.
		if _active_chatter_npc != null and (not is_instance_valid(_active_chatter_npc) or not bool(_active_chatter_npc.call(&"is_ambient_bubble_active"))):
			_active_chatter_npc = null

		var all_chatter_npcs: Array[Node2D] = []
		for vendor: VendorNpc in _current_floor.get_vendors():
			all_chatter_npcs.append(vendor)
		for bank: BankNpc in _current_floor.get_banks():
			all_chatter_npcs.append(bank)
		for qnpc: QuestNpc in _current_floor.get_quest_npcs():
			all_chatter_npcs.append(qnpc)

		for npc: Node2D in all_chatter_npcs:
			var dist: float = feet_pos.distance_to(npc.global_position)
			var overlaps_focus: bool = false
			if closest_e_node != null:
				overlaps_focus = (
					npc == closest_e_node
					or (
						absf(npc.global_position.x - closest_e_node.global_position.x) <= CHATTER_FOCUS_SUPPRESS_DX
						and absf(npc.global_position.y - closest_e_node.global_position.y) <= CHATTER_FOCUS_SUPPRESS_DY
					)
				)
			var suppress_bubble: bool = (
				_is_ghost
				or _ui_panel_blocks_skills
				or overlaps_focus
				or (_active_chatter_npc != null and _active_chatter_npc != npc)
			)
			var allow_new: bool = (_active_chatter_npc == null) and not suppress_bubble
			var active_now: bool = bool(npc.call(
				&"tick_ambient_chatter",
				delta,
				not _is_ghost and dist <= 220.0,
				suppress_bubble,
				allow_new,
				cam_x.x,
				cam_x.y
			))
			if active_now:
				_active_chatter_npc = npc
			elif _active_chatter_npc == npc:
				_active_chatter_npc = null

	# Compact inline [F] badge on the SINGLE closest eligible peer within 96px (including Ghosts;
	# hidden whenever a modal panel is already open, or if peer is stealthed non-party).
	var closest_peer_id: int = 0
	var closest_dist: float = PEER_INTERACT_RADIUS
	if not _ui_panel_blocks_skills and not skip_visual_nameplates:
		for pid_val: Variant in _remote_proxies.keys():
			var pid: int = int(pid_val)
			var proxy: RemotePlayerProxy = _remote_proxies[pid] as RemotePlayerProxy
			if not is_instance_valid(proxy):
				continue
			if proxy.is_stealthed_peer() and not proxy.is_party_member():
				continue
			var d: float = feet_pos.distance_to(proxy.global_position)
			if d <= closest_dist:
				closest_dist = d
				closest_peer_id = pid

	for pid_val: Variant in _remote_proxies.keys():
		var pid: int = int(pid_val)
		var proxy: RemotePlayerProxy = _remote_proxies[pid] as RemotePlayerProxy
		if is_instance_valid(proxy):
			var is_peer_foc: bool = (closest_peer_id > 0 and pid == closest_peer_id)
			proxy.set_interact_prompt_visible(is_peer_foc)
			var suppress_peer_label: bool = false
			if not is_peer_foc and closest_e_node != null:
				suppress_peer_label = (
					absf(proxy.global_position.x - closest_e_node.global_position.x) <= PEER_NPC_OVERLAP_DX
					and absf(proxy.global_position.y - closest_e_node.global_position.y) <= PEER_NPC_OVERLAP_DY
				)
			proxy.set_overlap_suppressed(suppress_peer_label)
			if not skip_visual_nameplates:
				proxy.clamp_speech_bubble_to_camera(cam_x.x, cam_x.y)

	# Scouting-safe proximity fade for regular enemy nameplates (360 -> 300 px; locked 100% if damaged/combat/telegraph).
	if not skip_visual_nameplates:
		for e_val: Variant in _enemy_proxies.values():
			if not (e_val is EnemyProxy) or not is_instance_valid(e_val):
				continue
			var eproxy: EnemyProxy = e_val as EnemyProxy
			if eproxy.is_boss or eproxy.is_dissolving():
				eproxy.set_nameplate_alpha(0.0)
				continue
			if eproxy.is_nameplate_forced_visible():
				eproxy.set_nameplate_alpha(1.0)
			else:
				var e_dist: float = feet_pos.distance_to(eproxy.global_position)
				eproxy.set_nameplate_alpha(_compute_enemy_nameplate_alpha(e_dist))

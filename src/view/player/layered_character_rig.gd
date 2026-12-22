class_name LayeredCharacterRig
extends Node2D
## Frame-synced multi-race modular pixel-art character rig mounted inside VisualPivot at (0, 0) (Slice 0.7 -> 0.12).
## Stacks 9 AnimatedSprite2D layers in strict back-to-front draw order with TEXTURE_FILTER_NEAREST
## and base offset = Vector2(0, -24) so all 5 playable races (48x48, feet at y=47) reuse 100% of
## existing weapon/offhand/armor sheets via per-slot integer pixel offsets (mirrored on flip_h).
## Strictly client-side: no-ops completely under --headless.

const BODY_SHEET_PATH: String = "res://assets/sprites/characters/sheets/human_body.png"
const ACTIVITY_TOOLS_SHEET_PATH: String = "res://assets/sprites/characters/sheets/activity_tools.png"
const LAYER_ORDER: Array[String] = [
	"back_accent",
	"body",
	"boots",
	"legs",
	"chest",
	"helm",
	"head_accent",
	"offhand",
	"weapon",
]
const GEAR_SLOTS: Array[String] = ["boots", "legs", "chest", "helm", "offhand", "weapon"]
const SPRITE_OFFSET: Vector2 = Vector2(0.0, -24.0)
const ATTACK_ANIM_DURATION_SEC: float = 0.27

var _body_sprite: AnimatedSprite2D = null
var _back_accent_sprite: AnimatedSprite2D = null
var _head_accent_sprite: AnimatedSprite2D = null
## Pre-allocated activity tool overlay (Slice 0.24 — zero queue_free churn, hidden during normal play/combat).
var _activity_tool_sprite: AnimatedSprite2D = null
var _activity_kind: int = 0
var _activity_tool_tier: int = 0
## slot_key -> AnimatedSprite2D
var _slot_sprites: Dictionary = {}
## Visible non-body sprites (accents + active gear) currently holding valid SpriteFrames.
var _active_sync_sprites: Array[AnimatedSprite2D] = []
## slot_key -> currently loaded sheet_path
var _slot_loaded_paths: Dictionary = {}
## slot_key -> currently applied equip_tint
var _slot_loaded_tints: Dictionary = {}

var _race_id: String = ""
var _race_config: RaceConfig = null
var _pending_race_id: String = "human"
var _has_pending_race: bool = true

var _desired_anim: StringName = &"idle"
var _facing: int = 1
var _attack_facing_lock_timer: float = 0.0
var _attack_locked_facing: int = 1
var _climb_moving: bool = false
var _attack_timer: float = 0.0
var _hit_flash_active: bool = false
var _last_synced_anim: StringName = &""
var _last_synced_frame: int = -1
var _last_synced_flip: bool = false
var _ui_preview_mode: bool = false
var _preview_paused: bool = false
var _pending_equipped_ids: Dictionary = {}
var _has_pending_equipped: bool = false


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		visible = false
		set_process(false)
		return

	_build_layer_stack()
	if _body_sprite != null:
		_body_sprite.frame_changed.connect(_on_body_frame_changed)
		_body_sprite.animation_changed.connect(_on_body_frame_changed)
	if _ui_preview_mode:
		_apply_ui_preview_material()

	var initial_race: String = _pending_race_id if _has_pending_race else "human"
	_has_pending_race = false
	apply_race(initial_race)

	if _has_pending_equipped:
		_has_pending_equipped = false
		apply_equipped_items(_pending_equipped_ids)
	else:
		_sync_all_gear_layers(true)
	if _preview_paused:
		set_preview_paused(true)


## Configures this rig for crisp unshaded UI paper-doll previews (zero lighting or physics-interp overhead).
func set_ui_preview_mode(enabled: bool) -> void:
	_ui_preview_mode = enabled
	if enabled:
		physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if is_node_ready():
		_apply_ui_preview_material()


func _apply_ui_preview_material() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var mat: CanvasItemMaterial = LightTextureCache.get_unshaded_material() if _ui_preview_mode else null
	var lmask: int = 0 if _ui_preview_mode else 1
	for spr: AnimatedSprite2D in [_back_accent_sprite, _body_sprite, _head_accent_sprite]:
		if spr != null:
			spr.material = mat
			spr.light_mask = lmask
	for spr_val: Variant in _slot_sprites.values():
		var spr: AnimatedSprite2D = spr_val as AnimatedSprite2D
		if spr != null:
			spr.material = mat
			spr.light_mask = lmask
	if _activity_tool_sprite != null:
		_activity_tool_sprite.material = mat
		_activity_tool_sprite.light_mask = lmask


## Pauses/resumes animation & processing when a paper-doll panel is hidden (zero background cost).
func set_preview_paused(paused: bool) -> void:
	_preview_paused = paused
	if DisplayServer.get_name() == "headless":
		return
	set_process(not paused)
	if _body_sprite == null or _body_sprite.sprite_frames == null:
		return
	if paused:
		if _body_sprite.is_playing():
			_body_sprite.pause()
	else:
		if not _body_sprite.is_playing() and _body_sprite.sprite_frames.has_animation(&"idle"):
			_body_sprite.play(&"idle")
		_sync_all_gear_layers(true)


func _build_layer_stack() -> void:
	for layer_name: String in LAYER_ORDER:
		var spr: AnimatedSprite2D = AnimatedSprite2D.new()
		spr.name = "Layer_%s" % layer_name
		spr.centered = true
		spr.offset = SPRITE_OFFSET
		spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		# Explicitly shaded (material = null, light_mask = 1) in world; overridden in set_ui_preview_mode().
		spr.material = null
		spr.light_mask = 1
		add_child(spr)
		if layer_name == "body":
			_body_sprite = spr
			spr.visible = true
		elif layer_name == "back_accent":
			_back_accent_sprite = spr
			spr.visible = false
		elif layer_name == "head_accent":
			_head_accent_sprite = spr
			spr.visible = false
		else:
			spr.visible = false
			_slot_sprites[layer_name] = spr
			_slot_loaded_paths[layer_name] = ""
			_slot_loaded_tints[layer_name] = Color.WHITE

	_activity_tool_sprite = AnimatedSprite2D.new()
	_activity_tool_sprite.name = "Layer_activity_tool"
	_activity_tool_sprite.centered = true
	_activity_tool_sprite.offset = SPRITE_OFFSET
	_activity_tool_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_activity_tool_sprite.material = null
	_activity_tool_sprite.light_mask = 1
	_activity_tool_sprite.visible = false
	add_child(_activity_tool_sprite)


## Swaps race body, racial accents, and per-slot integer gear offsets in place (zero queue_free churn).
func apply_race(race_id: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var norm_id: String = race_id.to_lower() if not race_id.is_empty() else "human"
	if _body_sprite == null:
		_pending_race_id = norm_id
		_has_pending_race = true
		return
	if norm_id == _race_id and _race_config != null:
		return

	var cfg: RaceConfig = RaceRegistry.get_race(norm_id)
	_race_config = cfg
	_race_id = cfg.race_id if cfg != null else "human"

	var prev_anim: StringName = _body_sprite.animation if _body_sprite.sprite_frames != null else _desired_anim
	var prev_frame: int = _body_sprite.frame
	var prev_prog: float = _body_sprite.frame_progress
	var was_playing: bool = _body_sprite.is_playing()

	var body_path: String = cfg.body_sheet_path if (cfg != null and not cfg.body_sheet_path.is_empty()) else BODY_SHEET_PATH
	var body_frames: SpriteFrames = AsepriteFramesCache.get_frames(body_path)
	if body_frames == null:
		body_frames = AsepriteFramesCache.get_frames(BODY_SHEET_PATH)
	_body_sprite.sprite_frames = body_frames
	_body_sprite.modulate = Color.WHITE

	if _back_accent_sprite != null:
		var back_path: String = cfg.back_accent_sheet_path if cfg != null else ""
		if not back_path.is_empty():
			var bsf: SpriteFrames = AsepriteFramesCache.get_frames(back_path)
			_back_accent_sprite.sprite_frames = bsf
			_back_accent_sprite.visible = bsf != null
		else:
			_back_accent_sprite.sprite_frames = null
			_back_accent_sprite.visible = false

	if _head_accent_sprite != null:
		var head_path: String = cfg.head_accent_sheet_path if cfg != null else ""
		if not head_path.is_empty():
			var hsf: SpriteFrames = AsepriteFramesCache.get_frames(head_path)
			_head_accent_sprite.sprite_frames = hsf
			_head_accent_sprite.visible = hsf != null
		else:
			_head_accent_sprite.sprite_frames = null
			_head_accent_sprite.visible = false

	_rebuild_active_sync_sprites()
	_apply_slot_offsets()

	if body_frames != null:
		var target_anim: StringName = prev_anim if body_frames.has_animation(prev_anim) else &"idle"
		_body_sprite.animation = target_anim
		var max_f: int = maxi(0, body_frames.get_frame_count(target_anim) - 1)
		_body_sprite.frame = clampi(prev_frame, 0, max_f)
		_body_sprite.frame_progress = prev_prog
		_body_sprite.flip_h = (_facing < 0)
		if not _preview_paused and (was_playing or not _body_sprite.is_playing()):
			_body_sprite.play(target_anim)

	_sync_all_gear_layers(true)


func _rebuild_active_sync_sprites() -> void:
	_active_sync_sprites.clear()
	if _back_accent_sprite != null and _back_accent_sprite.visible and _back_accent_sprite.sprite_frames != null:
		_active_sync_sprites.append(_back_accent_sprite)
	for slot_key: String in GEAR_SLOTS:
		var spr: AnimatedSprite2D = _slot_sprites.get(slot_key, null) as AnimatedSprite2D
		if spr != null and spr.visible and spr.sprite_frames != null:
			_active_sync_sprites.append(spr)
	if _head_accent_sprite != null and _head_accent_sprite.visible and _head_accent_sprite.sprite_frames != null:
		_active_sync_sprites.append(_head_accent_sprite)


## Applies per-race integer pixel offsets to each gear layer, mirroring X cleanly when facing left.
func _apply_slot_offsets() -> void:
	var eff_facing: int = _attack_locked_facing if _attack_facing_lock_timer > 0.0 else _facing
	var dir_x: float = 1.0 if eff_facing >= 0 else -1.0
	for slot_key: String in GEAR_SLOTS:
		var spr: AnimatedSprite2D = _slot_sprites.get(slot_key, null) as AnimatedSprite2D
		if spr == null:
			continue
		var slot_off: Vector2i = _race_config.get_slot_offset(slot_key) if _race_config != null else Vector2i.ZERO
		spr.offset = SPRITE_OFFSET + Vector2(float(slot_off.x) * dir_x, float(slot_off.y))
	if _activity_tool_sprite != null:
		var w_off: Vector2i = _race_config.get_slot_offset("weapon") if _race_config != null else Vector2i.ZERO
		_activity_tool_sprite.offset = SPRITE_OFFSET + Vector2(float(w_off.x) * dir_x, float(w_off.y))


## Captures ordered SpriteFrames textures + exact flip_h & per-slot mirrored offsets for lightweight
## silhouette afterimages (includes race body, back/head accents, and active gear layers).
func get_silhouette_snapshot() -> Dictionary:
	if DisplayServer.get_name() == "headless" or _body_sprite == null or _body_sprite.sprite_frames == null:
		return {}
	var anim: StringName = _body_sprite.animation
	var frm: int = _body_sprite.frame
	if not _body_sprite.sprite_frames.has_animation(anim):
		return {}
	var body_cnt: int = _body_sprite.sprite_frames.get_frame_count(anim)
	if body_cnt <= 0:
		return {}

	var layers: Array[Dictionary] = []
	for layer_name: String in LAYER_ORDER:
		var spr: AnimatedSprite2D = null
		if layer_name == "body":
			spr = _body_sprite
		elif layer_name == "back_accent":
			spr = _back_accent_sprite
		elif layer_name == "head_accent":
			spr = _head_accent_sprite
		else:
			spr = _slot_sprites.get(layer_name, null) as AnimatedSprite2D
		if spr == null or not spr.visible or spr.sprite_frames == null or not spr.sprite_frames.has_animation(anim):
			continue
		var cnt: int = spr.sprite_frames.get_frame_count(anim)
		if cnt <= 0:
			continue
		var tex: Texture2D = spr.sprite_frames.get_frame_texture(anim, clampi(frm, 0, cnt - 1))
		if tex != null:
			layers.append({"tex": tex, "offset": spr.offset})

	if layers.is_empty():
		return {}
	return {
		"layers": layers,
		"flip_h": _body_sprite.flip_h,
	}


## Updates all 6 equipment layers from equipped_item_ids.
## Un-arted items (equip_sheet_path == "") cleanly hide their gear layer (base rig only, zero greybox).
func apply_equipped_items(equipped_ids: Dictionary) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if _body_sprite == null:
		_pending_equipped_ids = equipped_ids.duplicate()
		_has_pending_equipped = true
		return

	var any_changed: bool = false
	for slot_key: String in GEAR_SLOTS:
		var spr: AnimatedSprite2D = _slot_sprites.get(slot_key, null) as AnimatedSprite2D
		if spr == null:
			continue
		var item_id: String = str(equipped_ids.get(slot_key, ""))
		var target_path: String = ""
		var target_tint: Color = Color.WHITE
		if not item_id.is_empty():
			var cfg: ItemConfig = ItemRegistry.get_item(item_id)
			if cfg != null:
				if slot_key == "offhand" and cfg.weapon_type == ItemConfig.WeaponType.DAGGER:
					target_path = ItemConfig.OFFHAND_DAGGER_SHEET_PATH
					target_tint = cfg.equip_tint
				elif not cfg.equip_sheet_path.is_empty():
					target_path = cfg.equip_sheet_path
					target_tint = cfg.equip_tint

		var current_path: String = str(_slot_loaded_paths.get(slot_key, ""))
		var current_tint: Color = _slot_loaded_tints.get(slot_key, Color.WHITE) as Color
		if target_path != current_path:
			any_changed = true
			_slot_loaded_paths[slot_key] = target_path
			_slot_loaded_tints[slot_key] = target_tint
			if target_path.is_empty():
				spr.sprite_frames = null
				spr.visible = false
				spr.modulate = Color.WHITE
			else:
				var sf: SpriteFrames = AsepriteFramesCache.get_frames(target_path)
				spr.sprite_frames = sf
				var hide_for_act: bool = _activity_kind != 0 and (slot_key == "weapon" or slot_key == "offhand")
				spr.visible = (sf != null) and not hide_for_act
				spr.modulate = target_tint
		elif not target_tint.is_equal_approx(current_tint):
			_slot_loaded_tints[slot_key] = target_tint
			spr.modulate = target_tint

	if any_changed:
		_rebuild_active_sync_sprites()
		_apply_slot_offsets()
		# Guardrail: Force immediate gear-layer alignment to body's current frame & flip_h even while stationary.
		_sync_all_gear_layers(true)


## Drives animation state with attack-priority protection:
## Active attack playback is never stomped by idle/walk/run/jump/fall, while dodge/climb/cast interrupt cleanly.
func set_motion_state(anim_name: StringName, facing: int, climb_moving: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var norm_facing: int = 1 if facing >= 0 else -1
	var interrupted_attack: bool = _attack_timer > 0.0 and (anim_name == &"dodge" or anim_name == &"climb" or anim_name == &"cast")
	if _activity_kind != 0 and (anim_name == &"dodge" or anim_name == &"climb"):
		set_activity_state(0, 0)
	if not interrupted_attack and _desired_anim == anim_name and _facing == norm_facing and _climb_moving == climb_moving:
		return
	var facing_changed: bool = (_facing != norm_facing)
	_facing = norm_facing
	_climb_moving = climb_moving
	if interrupted_attack:
		_attack_timer = 0.0
		_attack_facing_lock_timer = 0.0
	_desired_anim = anim_name
	if facing_changed or interrupted_attack:
		_apply_slot_offsets()
	_apply_current_animation()


## Pins visual sprite facing & mirrored per-race gear offsets to authoritative swing direction
## for the brief active swing frames (0.14s-0.24s) so mid-swing taps never flip the sprite backward.
func lock_attack_facing(dir_x: int, duration_sec: float = 0.16) -> void:
	if DisplayServer.get_name() == "headless":
		return
	_attack_locked_facing = 1 if dir_x >= 0 else -1
	_attack_facing_lock_timer = clampf(duration_sec, 0.14, 0.24)
	_apply_slot_offsets()
	_apply_current_animation()


func clear_attack_facing_lock() -> void:
	if _attack_facing_lock_timer <= 0.0:
		return
	_attack_facing_lock_timer = 0.0
	_apply_slot_offsets()
	_apply_current_animation()


func trigger_attack_anim(duration_sec: float = ATTACK_ANIM_DURATION_SEC) -> void:
	if DisplayServer.get_name() == "headless" or _body_sprite == null or _body_sprite.sprite_frames == null:
		return
	if _desired_anim == &"dodge" or _desired_anim == &"climb":
		return
	if _activity_kind != 0:
		set_activity_state(0, 0)
	var eff_dur: float = clampf(duration_sec, 0.18, 0.46)
	_attack_timer = eff_dur
	if _body_sprite.sprite_frames.has_animation(&"attack"):
		_body_sprite.speed_scale = clampf(ATTACK_ANIM_DURATION_SEC / eff_dur, 0.62, 1.38)
		_body_sprite.animation = &"attack"
		_body_sprite.frame = 0
		_body_sprite.frame_progress = 0.0
		_body_sprite.play(&"attack")
	_sync_all_gear_layers(true)


## Drives dedicated gathering & crafting tool overlay animations (Slice 0.24).
## Temporarily hides combat weapon + offhand layers and restores them immediately when activity_kind == 0.
## Applies dynamic T0/T1/T2 tier tinting strictly to gathering tools; crafting tools stay neutral Color.WHITE.
func set_activity_state(activity_kind: int, tool_tier: int) -> void:
	if DisplayServer.get_name() == "headless" or _ui_preview_mode:
		return
	var eff_kind: int = activity_kind if (_desired_anim != &"dodge" and _desired_anim != &"climb") else 0
	var eff_tier: int = clampi(tool_tier, 0, 2)
	if eff_kind == _activity_kind and eff_tier == _activity_tool_tier:
		return
	var prev_kind: int = _activity_kind
	_activity_kind = eff_kind
	_activity_tool_tier = eff_tier
	if _activity_tool_sprite == null:
		return

	var tag_name: StringName = _activity_kind_to_tag(_activity_kind)
	if tag_name == &"":
		_activity_tool_sprite.visible = false
		if _activity_tool_sprite.is_playing():
			_activity_tool_sprite.stop()
		_restore_combat_hand_layers()
		return

	if _activity_tool_sprite.sprite_frames == null:
		_activity_tool_sprite.sprite_frames = AsepriteFramesCache.get_frames(ACTIVITY_TOOLS_SHEET_PATH)
	if _activity_tool_sprite.sprite_frames == null or not _activity_tool_sprite.sprite_frames.has_animation(tag_name):
		_activity_tool_sprite.visible = false
		_restore_combat_hand_layers()
		return

	for hand_slot: String in ["weapon", "offhand"]:
		var hspr: AnimatedSprite2D = _slot_sprites.get(hand_slot, null) as AnimatedSprite2D
		if hspr != null:
			hspr.visible = false
	_rebuild_active_sync_sprites()

	_activity_tool_sprite.modulate = _get_activity_tool_tint(_activity_kind, _activity_tool_tier)
	var eff_facing: int = _attack_locked_facing if _attack_facing_lock_timer > 0.0 else _facing
	_activity_tool_sprite.flip_h = (eff_facing < 0)
	_apply_slot_offsets()
	_activity_tool_sprite.visible = true
	if prev_kind != _activity_kind or _activity_tool_sprite.animation != tag_name:
		_activity_tool_sprite.animation = tag_name
		_activity_tool_sprite.frame = 0
		_activity_tool_sprite.frame_progress = 0.0
		_activity_tool_sprite.play(tag_name)
	elif not _activity_tool_sprite.is_playing() and _activity_tool_sprite.sprite_frames.get_animation_loop(tag_name):
		_activity_tool_sprite.play(tag_name)


func _restore_combat_hand_layers() -> void:
	for hand_slot: String in ["weapon", "offhand"]:
		var hspr: AnimatedSprite2D = _slot_sprites.get(hand_slot, null) as AnimatedSprite2D
		if hspr != null:
			hspr.visible = (hspr.sprite_frames != null)
	_rebuild_active_sync_sprites()
	_sync_all_gear_layers(true)


static func _activity_kind_to_tag(kind: int) -> StringName:
	match kind:
		PlayerCombatState.ActivityKind.MINING:
			return &"mining"
		PlayerCombatState.ActivityKind.LOGGING:
			return &"logging"
		PlayerCombatState.ActivityKind.BOTANY:
			return &"botany"
		PlayerCombatState.ActivityKind.SKINNING:
			return &"skinning"
		PlayerCombatState.ActivityKind.FISHING_WAIT:
			return &"fishing_hold"
		PlayerCombatState.ActivityKind.FISHING_REEL:
			return &"fishing_reel"
		PlayerCombatState.ActivityKind.CRAFT_SMITH:
			return &"craft_smith"
		PlayerCombatState.ActivityKind.CRAFT_COOK:
			return &"craft_cook"
		PlayerCombatState.ActivityKind.CRAFT_ALCHEMY:
			return &"craft_alchemy"
		PlayerCombatState.ActivityKind.CRAFT_GENERAL:
			return &"craft_general"
		_:
			return &""


static func _get_activity_tool_tint(kind: int, tool_tier: int) -> Color:
	# Guardrail: Crafting tools ALWAYS render at neutral Color.WHITE to preserve natural hammer/ladle/flask colors.
	if kind >= PlayerCombatState.ActivityKind.CRAFT_SMITH:
		return Color.WHITE
	if tool_tier <= 0:
		return Color(0.82, 0.75, 0.68, 1.0) # Tier 0: weathered rustic iron/wood
	if tool_tier == 1:
		return Color(1.0, 1.0, 1.0, 1.0) # Tier 1: crisp forged iron / ashwood
	# Tier 2: gleaming cobalt / obsidian / emerald heartwood per gathering discipline
	match kind:
		PlayerCombatState.ActivityKind.SKINNING:
			return Color(0.86, 0.72, 1.0, 1.0) # Obsidian violet sheen
		PlayerCombatState.ActivityKind.FISHING_WAIT, PlayerCombatState.ActivityKind.FISHING_REEL:
			return Color(0.76, 1.0, 0.86, 1.0) # Fungal Heartwood sheen
		_:
			return Color(0.64, 0.86, 1.0, 1.0) # Deep Cobalt steel sheen


## Alpha-safe hit-flash: boosts brightness on the parent rig node so body, accents, and gear all flash together
## while preserving parent VisualPivot Ghost/Stealth alpha.
func set_hit_flash(active: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if _hit_flash_active == active:
		return
	_hit_flash_active = active
	modulate = Color(2.6, 2.6, 2.6, 1.0) if active else Color.WHITE


func _process(delta: float) -> void:
	var needs_refresh: bool = false
	if _attack_facing_lock_timer > 0.0:
		_attack_facing_lock_timer = maxf(0.0, _attack_facing_lock_timer - delta)
		if _attack_facing_lock_timer <= 0.0:
			_apply_slot_offsets()
			needs_refresh = true
	if _attack_timer > 0.0:
		_attack_timer = maxf(0.0, _attack_timer - delta)
		if _attack_timer <= 0.0:
			needs_refresh = true
	if needs_refresh:
		_apply_current_animation()


func _on_body_frame_changed() -> void:
	_sync_all_gear_layers(false)


func _apply_current_animation() -> void:
	if _body_sprite == null or _body_sprite.sprite_frames == null:
		return

	var active_anim: StringName = &"attack" if _attack_timer > 0.0 else _desired_anim
	if active_anim != &"attack" and not is_equal_approx(_body_sprite.speed_scale, 1.0):
		_body_sprite.speed_scale = 1.0
	if not _body_sprite.sprite_frames.has_animation(active_anim):
		active_anim = &"idle"

	var eff_facing: int = _attack_locked_facing if _attack_facing_lock_timer > 0.0 else _facing
	var want_flip: bool = (eff_facing < 0)
	var flip_changed: bool = _body_sprite.flip_h != want_flip
	if flip_changed:
		_body_sprite.flip_h = want_flip
		if _activity_tool_sprite != null and _activity_tool_sprite.visible:
			_activity_tool_sprite.flip_h = want_flip

	var anim_changed: bool = _body_sprite.animation != active_anim
	if anim_changed:
		_body_sprite.animation = active_anim
		_body_sprite.frame = 0
		_body_sprite.frame_progress = 0.0

	if active_anim == &"climb" and not _climb_moving:
		if _body_sprite.is_playing():
			_body_sprite.pause()
	elif not _body_sprite.is_playing():
		var loops: bool = _body_sprite.sprite_frames.get_animation_loop(active_anim)
		var last_frame: int = maxi(0, _body_sprite.sprite_frames.get_frame_count(active_anim) - 1)
		if loops or _body_sprite.frame < last_frame:
			_body_sprite.play(active_anim)

	if flip_changed or anim_changed:
		_sync_all_gear_layers(false)


func _sync_all_gear_layers(force: bool = false) -> void:
	if _body_sprite == null or _active_sync_sprites.is_empty():
		return
	var anim: StringName = _body_sprite.animation
	var frm: int = _body_sprite.frame
	var flipped: bool = _body_sprite.flip_h
	if not force and anim == _last_synced_anim and frm == _last_synced_frame and flipped == _last_synced_flip:
		return
	_last_synced_anim = anim
	_last_synced_frame = frm
	_last_synced_flip = flipped
	var prog: float = _body_sprite.frame_progress

	for spr: AnimatedSprite2D in _active_sync_sprites:
		if spr == null or spr.sprite_frames == null:
			continue
		if spr.sprite_frames.has_animation(anim):
			var max_idx: int = maxi(0, spr.sprite_frames.get_frame_count(anim) - 1)
			if spr.animation != anim:
				spr.animation = anim
			var clamped_frm: int = mini(frm, max_idx)
			if spr.frame != clamped_frm:
				spr.frame = clamped_frm
			spr.frame_progress = prog
			if spr.flip_h != flipped:
				spr.flip_h = flipped
			if spr.is_playing():
				spr.stop()

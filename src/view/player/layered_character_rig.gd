class_name LayeredCharacterRig
extends Node2D
## Frame-synced modular pixel-art character rig mounted inside VisualPivot at (0, 0) (Slice 0.7).
## Stacks 7 AnimatedSprite2D layers in strict back-to-front draw order with TEXTURE_FILTER_NEAREST
## and offset = Vector2(0, -24) so 48x48 frames (feet at y=47) anchor pixel-perfectly on the floor.
## Strictly client-side: no-ops completely under --headless.

const BODY_SHEET_PATH: String = "res://assets/sprites/characters/sheets/human_body.png"
const LAYER_ORDER: Array[String] = ["body", "boots", "legs", "chest", "helm", "offhand", "weapon"]
const GEAR_SLOTS: Array[String] = ["boots", "legs", "chest", "helm", "offhand", "weapon"]
const SPRITE_OFFSET: Vector2 = Vector2(0.0, -24.0)
const ATTACK_ANIM_DURATION_SEC: float = 0.27

var _body_sprite: AnimatedSprite2D = null
## slot_key -> AnimatedSprite2D
var _slot_sprites: Dictionary = {}
## Visible gear sprites currently holding valid SpriteFrames (avoids iterating empty slots).
var _active_gear_sprites: Array[AnimatedSprite2D] = []
## slot_key -> currently loaded sheet_path
var _slot_loaded_paths: Dictionary = {}

var _desired_anim: StringName = &"idle"
var _facing: int = 1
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
	var body_frames: SpriteFrames = AsepriteFramesCache.get_frames(BODY_SHEET_PATH)
	if _body_sprite != null and body_frames != null:
		_body_sprite.sprite_frames = body_frames
		_body_sprite.frame_changed.connect(_on_body_frame_changed)
		_body_sprite.animation_changed.connect(_on_body_frame_changed)
		_body_sprite.play(&"idle")
	if _ui_preview_mode:
		_apply_ui_preview_material()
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
	if _body_sprite != null:
		_body_sprite.material = mat
		_body_sprite.light_mask = lmask
	for spr_val: Variant in _slot_sprites.values():
		var spr: AnimatedSprite2D = spr_val as AnimatedSprite2D
		if spr != null:
			spr.material = mat
			spr.light_mask = lmask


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
		# Explicitly shaded (material = null) so Sanctuary braziers & PointLight2D lanterns light the rig.
		spr.material = null
		add_child(spr)
		if layer_name == "body":
			_body_sprite = spr
			spr.visible = true
		else:
			spr.visible = false
			_slot_sprites[layer_name] = spr
			_slot_loaded_paths[layer_name] = ""


## Captures current SpriteFrames textures + exact flip_h & foot-anchor offset for lightweight silhouette afterimages.
## Zero node duplication or image allocation (references cached SpriteFrames textures directly).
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
	var body_tex: Texture2D = _body_sprite.sprite_frames.get_frame_texture(anim, clampi(frm, 0, body_cnt - 1))
	if body_tex == null:
		return {}
	var gear_texs: Array[Texture2D] = []
	for spr: AnimatedSprite2D in _active_gear_sprites:
		if spr != null and spr.visible and spr.sprite_frames != null and spr.sprite_frames.has_animation(anim):
			var g_cnt: int = spr.sprite_frames.get_frame_count(anim)
			if g_cnt > 0:
				var gt: Texture2D = spr.sprite_frames.get_frame_texture(anim, clampi(frm, 0, g_cnt - 1))
				if gt != null:
					gear_texs.append(gt)
	return {
		"body_tex": body_tex,
		"gear_textures": gear_texs,
		"flip_h": _body_sprite.flip_h,
		"offset": SPRITE_OFFSET,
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
		if not item_id.is_empty():
			var cfg: ItemConfig = ItemRegistry.get_item(item_id)
			if cfg != null and not cfg.equip_sheet_path.is_empty():
				target_path = cfg.equip_sheet_path

		var current_path: String = str(_slot_loaded_paths.get(slot_key, ""))
		if target_path != current_path:
			any_changed = true
			_slot_loaded_paths[slot_key] = target_path
			if target_path.is_empty():
				spr.sprite_frames = null
				spr.visible = false
			else:
				var sf: SpriteFrames = AsepriteFramesCache.get_frames(target_path)
				spr.sprite_frames = sf
				spr.visible = sf != null

	if any_changed:
		_active_gear_sprites.clear()
		for slot_key: String in GEAR_SLOTS:
			var spr: AnimatedSprite2D = _slot_sprites.get(slot_key, null) as AnimatedSprite2D
			if spr != null and spr.visible and spr.sprite_frames != null:
				_active_gear_sprites.append(spr)
		# Guardrail: Force immediate gear-layer alignment to body's current frame & flip_h even while stationary.
		_sync_all_gear_layers(true)


## Drives animation state with attack-priority protection:
## Active attack playback is never stomped by idle/walk/run/jump/fall, while dodge/climb/cast interrupt cleanly.
func set_motion_state(anim_name: StringName, facing: int, climb_moving: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var norm_facing: int = 1 if facing >= 0 else -1
	var interrupted_attack: bool = _attack_timer > 0.0 and (anim_name == &"dodge" or anim_name == &"climb" or anim_name == &"cast")
	if not interrupted_attack and _desired_anim == anim_name and _facing == norm_facing and _climb_moving == climb_moving:
		return
	_facing = norm_facing
	_climb_moving = climb_moving
	if interrupted_attack:
		_attack_timer = 0.0
	_desired_anim = anim_name
	_apply_current_animation()


func trigger_attack_anim() -> void:
	if DisplayServer.get_name() == "headless" or _body_sprite == null or _body_sprite.sprite_frames == null:
		return
	if _desired_anim == &"dodge" or _desired_anim == &"climb":
		return
	_attack_timer = ATTACK_ANIM_DURATION_SEC
	if _body_sprite.sprite_frames.has_animation(&"attack"):
		_body_sprite.animation = &"attack"
		_body_sprite.frame = 0
		_body_sprite.frame_progress = 0.0
		_body_sprite.play(&"attack")
	_sync_all_gear_layers(true)


## Alpha-safe hit-flash: boosts brightness on the child rig node while preserving parent Ghost/Stealth alpha.
func set_hit_flash(active: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if _hit_flash_active == active:
		return
	_hit_flash_active = active
	modulate = Color(2.6, 2.6, 2.6, 1.0) if active else Color.WHITE


func _process(delta: float) -> void:
	if _attack_timer > 0.0:
		_attack_timer = maxf(0.0, _attack_timer - delta)
		if _attack_timer <= 0.0:
			_apply_current_animation()


func _on_body_frame_changed() -> void:
	_sync_all_gear_layers(false)


func _apply_current_animation() -> void:
	if _body_sprite == null or _body_sprite.sprite_frames == null:
		return

	var active_anim: StringName = &"attack" if _attack_timer > 0.0 else _desired_anim
	if not _body_sprite.sprite_frames.has_animation(active_anim):
		active_anim = &"idle"

	var want_flip: bool = (_facing < 0)
	var flip_changed: bool = _body_sprite.flip_h != want_flip
	if flip_changed:
		_body_sprite.flip_h = want_flip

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
	if _body_sprite == null or _active_gear_sprites.is_empty():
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

	for spr: AnimatedSprite2D in _active_gear_sprites:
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

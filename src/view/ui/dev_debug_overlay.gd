class_name DevDebugOverlay
extends CanvasLayer
## Client-only Phase 0 development overlay (Slice 0.2).
## Shows Peer ID, floor_id / layer_id, Level, Party status, and server-validated dev controls.

signal level_up_requested
signal party_toggle_requested
signal class_switch_requested
signal bot_toggle_requested
signal god_mode_toggle_requested
signal clear_lockouts_requested
signal damage_boss_half_requested
signal tp_floor2_requested
signal audio_mute_toggle_requested

const NOTICE_DURATION_SEC: float = 4.5

@onready var _peer_label: Label = $Panel/VBox/PeerLabel
@onready var _zone_label: Label = $Panel/VBox/ZoneLabel
@onready var _level_label: Label = $Panel/VBox/LevelLabel
@onready var _party_label: Label = $Panel/VBox/PartyLabel
@onready var _level_up_button: Button = $Panel/VBox/Buttons/LevelUpButton
@onready var _party_toggle_button: Button = $Panel/VBox/Buttons/PartyToggleButton
@onready var _class_switch_button: Button = $Panel/VBox/ClassSwitchButton
@onready var _bot_toggle_button: Button = $Panel/VBox/DevRow1/BotToggleButton
@onready var _god_mode_button: Button = $Panel/VBox/DevRow1/GodModeButton
@onready var _clear_lockout_button: Button = $Panel/VBox/DevRow2/ClearLockoutButton
@onready var _damage_boss_button: Button = $Panel/VBox/DevRow2/DamageBossButton
@onready var _tp_floor2_button: Button = $Panel/VBox/DevRow3/TpFloor2Button
@onready var _audio_mute_button: Button = $Panel/VBox/DevRow3/AudioMuteButton
@onready var _notice_label: Label = $NoticeLabel

var _notice_timer: float = 0.0


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		visible = false
		set_process(false)
		return

	for btn: Button in [
		_level_up_button,
		_party_toggle_button,
		_class_switch_button,
		_bot_toggle_button,
		_god_mode_button,
		_clear_lockout_button,
		_damage_boss_button,
		_tp_floor2_button,
		_audio_mute_button,
	]:
		btn.focus_mode = Control.FOCUS_NONE
	_level_up_button.pressed.connect(_on_level_up_pressed)
	_party_toggle_button.pressed.connect(_on_party_toggle_pressed)
	_class_switch_button.pressed.connect(_on_class_switch_pressed)
	_bot_toggle_button.pressed.connect(func() -> void: _bot_toggle_button.release_focus(); bot_toggle_requested.emit())
	_god_mode_button.pressed.connect(func() -> void: _god_mode_button.release_focus(); god_mode_toggle_requested.emit())
	_clear_lockout_button.pressed.connect(func() -> void: _clear_lockout_button.release_focus(); clear_lockouts_requested.emit())
	_damage_boss_button.pressed.connect(func() -> void: _damage_boss_button.release_focus(); damage_boss_half_requested.emit())
	_tp_floor2_button.pressed.connect(func() -> void: _tp_floor2_button.release_focus(); tp_floor2_requested.emit())
	_audio_mute_button.pressed.connect(func() -> void: _audio_mute_button.release_focus(); audio_mute_toggle_requested.emit())
	_notice_label.visible = false
	visible = false


func _process(delta: float) -> void:
	if _notice_timer > 0.0:
		_notice_timer = maxf(0.0, _notice_timer - delta)
		if _notice_timer <= 0.0 and _notice_label != null:
			_notice_label.visible = false


func set_peer_id(peer_id: int) -> void:
	if _peer_label != null:
		_peer_label.text = "Peer ID: %d" % peer_id


func set_zone_state(floor_id: String, layer_id: String, level: int) -> void:
	if _zone_label != null:
		_zone_label.text = "Floor: %s  |  Layer: %s" % [floor_id, layer_id]
	if _level_label != null:
		_level_label.text = "Level: %d" % level


func set_party_state(party_id: int, member_ids: Array[int]) -> void:
	if _party_label != null:
		if party_id > 0:
			_party_label.text = "Party: #%d %s" % [party_id, str(member_ids)]
		else:
			_party_label.text = "Party: Solo"
	if _party_toggle_button != null:
		_party_toggle_button.text = "Leave Party" if party_id > 0 else "Party Up"


func show_notice(message: String, is_error: bool) -> void:
	if _notice_label == null:
		return
	_notice_label.text = message
	_notice_label.modulate = Color(1.0, 0.42, 0.42, 1.0) if is_error else Color(0.45, 0.96, 0.72, 1.0)
	_notice_label.visible = true
	_notice_timer = NOTICE_DURATION_SEC


func set_class_id(class_id: String) -> void:
	if _class_switch_button != null:
		var idx: int = NetworkSession.CLASS_CYCLE.find(class_id)
		var next_id: String = NetworkSession.CLASS_CYCLE[(idx + 1) % NetworkSession.CLASS_CYCLE.size()]
		_class_switch_button.text = "Switch Class (%s -> %s)" % [class_id.capitalize(), next_id.capitalize()]


func set_bot_enabled(enabled: bool) -> void:
	if _bot_toggle_button != null:
		_bot_toggle_button.text = "Auto-Pilot: ON" if enabled else "Auto-Pilot: OFF"
		_bot_toggle_button.modulate = Color(0.45, 0.96, 0.62, 1.0) if enabled else Color.WHITE


func set_god_mode_enabled(enabled: bool) -> void:
	if _god_mode_button != null:
		_god_mode_button.text = "God Mode: ON" if enabled else "God Mode: OFF"
		_god_mode_button.modulate = Color(1.0, 0.85, 0.35, 1.0) if enabled else Color.WHITE


func set_audio_muted(is_muted: bool) -> void:
	if _audio_mute_button != null:
		_audio_mute_button.text = "Audio: MUTE" if is_muted else "Audio: ON"
		_audio_mute_button.modulate = Color(0.72, 0.74, 0.80, 1.0) if is_muted else Color(0.55, 0.96, 0.72, 1.0)


func _on_level_up_pressed() -> void:
	_level_up_button.release_focus()
	level_up_requested.emit()


func _on_party_toggle_pressed() -> void:
	_party_toggle_button.release_focus()
	party_toggle_requested.emit()


func _on_class_switch_pressed() -> void:
	_class_switch_button.release_focus()
	class_switch_requested.emit()

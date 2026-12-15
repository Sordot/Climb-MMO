class_name DevDebugOverlay
extends CanvasLayer
## Client-only Phase 0 development overlay (Slice 0.2).
## Shows Peer ID, floor_id / layer_id, Level, Party status, and server-validated dev controls.

signal level_up_requested
signal party_toggle_requested
signal class_switch_requested

const NOTICE_DURATION_SEC: float = 4.5

@onready var _peer_label: Label = $Panel/VBox/PeerLabel
@onready var _zone_label: Label = $Panel/VBox/ZoneLabel
@onready var _level_label: Label = $Panel/VBox/LevelLabel
@onready var _party_label: Label = $Panel/VBox/PartyLabel
@onready var _level_up_button: Button = $Panel/VBox/Buttons/LevelUpButton
@onready var _party_toggle_button: Button = $Panel/VBox/Buttons/PartyToggleButton
@onready var _class_switch_button: Button = $Panel/VBox/ClassSwitchButton
@onready var _notice_label: Label = $NoticeLabel

var _notice_timer: float = 0.0


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		visible = false
		set_process(false)
		return

	_level_up_button.focus_mode = Control.FOCUS_NONE
	_party_toggle_button.focus_mode = Control.FOCUS_NONE
	_class_switch_button.focus_mode = Control.FOCUS_NONE
	_level_up_button.pressed.connect(_on_level_up_pressed)
	_party_toggle_button.pressed.connect(_on_party_toggle_pressed)
	_class_switch_button.pressed.connect(_on_class_switch_pressed)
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


func _on_level_up_pressed() -> void:
	_level_up_button.release_focus()
	level_up_requested.emit()


func _on_party_toggle_pressed() -> void:
	_party_toggle_button.release_focus()
	party_toggle_requested.emit()


func _on_class_switch_pressed() -> void:
	_class_switch_button.release_focus()
	class_switch_requested.emit()

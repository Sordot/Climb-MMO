class_name PeerContextMenu
extends CanvasLayer
## Compact client-only popup menu for interacting with nearby or partied peers (Slice 0.6d polished).
## Triggered via [F] near a RemotePlayerProxy or clicking a member in PartyFramesHud.

signal inspect_requested(peer_id: int)
signal invite_party_requested(peer_id: int)
signal kick_party_requested(peer_id: int)
signal trade_requested(peer_id: int)

var _target_peer_id: int = 0
var _party_action_is_kick: bool = false

@onready var _panel: PanelContainer = $MenuPanel
@onready var _title_label: Label = $MenuPanel/VBox/TitleLabel
@onready var _inspect_btn: Button = $MenuPanel/VBox/InspectButton
@onready var _party_btn: Button = $MenuPanel/VBox/PartyButton
@onready var _trade_btn: Button = $MenuPanel/VBox/TradeButton
@onready var _cancel_btn: Button = $MenuPanel/VBox/CancelButton


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		visible = false
		return
	visible = false
	UiThemeFactory.apply_theme(self)
	if _panel != null:
		_panel.add_theme_stylebox_override(&"panel", UiThemeFactory.make_box(UiThemeFactory.COL_MODAL_BG, UiThemeFactory.COL_GOLD, 2, 5, 10, 8))
	for btn: Button in [_inspect_btn, _party_btn, _trade_btn, _cancel_btn]:
		btn.focus_mode = Control.FOCUS_NONE
	_inspect_btn.pressed.connect(_on_inspect_pressed)
	_party_btn.pressed.connect(_on_party_pressed)
	_trade_btn.pressed.connect(_on_trade_pressed)
	_cancel_btn.pressed.connect(func() -> void: visible = false)


func open_for_peer(
	target_peer_id: int,
	screen_pos: Vector2,
	target_in_my_party: bool,
	i_am_leader: bool,
	local_is_ghost: bool,
	target_is_ghost: bool
) -> void:
	if target_peer_id <= 0:
		return
	_target_peer_id = target_peer_id
	_title_label.text = "Player P%d%s" % [target_peer_id, " [GHOST]" if target_is_ghost else ""]

	if target_in_my_party:
		_party_action_is_kick = true
		_party_btn.text = "Kick from Party"
		_party_btn.visible = i_am_leader
	else:
		_party_action_is_kick = false
		_party_btn.text = "Invite to Party"
		_party_btn.visible = true

	var ghost_blocked: bool = local_is_ghost or target_is_ghost
	_trade_btn.disabled = ghost_blocked
	_trade_btn.text = "Trade (Ghost Disabled)" if ghost_blocked else "Trade"

	visible = true
	if _panel != null:
		_panel.reset_size()
		var vp_size: Vector2 = get_viewport().get_visible_rect().size
		var clamped: Vector2 = Vector2(
			clampf(screen_pos.x, 10.0, maxf(10.0, vp_size.x - _panel.size.x - 10.0)),
			clampf(screen_pos.y, 10.0, maxf(10.0, vp_size.y - _panel.size.y - 10.0))
		)
		_panel.position = clamped


func _on_inspect_pressed() -> void:
	visible = false
	if _target_peer_id > 0:
		inspect_requested.emit(_target_peer_id)


func _on_party_pressed() -> void:
	visible = false
	if _target_peer_id <= 0:
		return
	if _party_action_is_kick:
		kick_party_requested.emit(_target_peer_id)
	else:
		invite_party_requested.emit(_target_peer_id)


func _on_trade_pressed() -> void:
	visible = false
	if _target_peer_id > 0:
		trade_requested.emit(_target_peer_id)

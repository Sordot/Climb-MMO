class_name DevDebugOverlay
extends CanvasLayer
## Decluttered client-only viewport overlay (Slice 0.6b).
## Displays transient server notice banners, a subtle [Esc] Menu | [F3] Telemetry hint,
## and an optional F3-toggleable compact telemetry readout (hidden by default).
## All testing buttons now live cleanly inside SystemMenu -> Dev Tools.

const NOTICE_DURATION_SEC: float = 4.5

@onready var _telemetry_panel: Control = $TelemetryPanel
@onready var _top_line: Label = $TelemetryPanel/VBox/TopLine
@onready var _party_line: Label = $TelemetryPanel/VBox/PartyLine
@onready var _menu_hint: Label = $MenuHintLabel
@onready var _notice_center: CenterContainer = $NoticeCenter
@onready var _notice_banner: PanelContainer = $NoticeCenter/NoticeBanner
@onready var _notice_label: Label = $NoticeCenter/NoticeBanner/NoticeLabel

var _peer_id: int = 0
var _floor_id: String = "-"
var _layer_id: String = "-"
var _level: int = 1
var _notice_timer: float = 0.0
var _telemetry_visible: bool = false


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		visible = false
		set_process(false)
		return

	UiThemeFactory.apply_theme(self)
	if _menu_hint != null:
		UiThemeFactory.apply_hud_outline(_menu_hint, 2)
	if _notice_label != null:
		UiThemeFactory.apply_hud_outline(_notice_label, 2)
	_telemetry_panel.visible = false
	_notice_center.visible = false
	visible = false


func _process(delta: float) -> void:
	if _notice_timer > 0.0:
		_notice_timer = maxf(0.0, _notice_timer - delta)
		if _notice_timer <= 0.0 and _notice_center != null:
			_notice_center.visible = false


func set_telemetry_visible(shown: bool) -> void:
	_telemetry_visible = shown
	if _telemetry_panel != null:
		_telemetry_panel.visible = _telemetry_visible


func is_telemetry_visible() -> bool:
	return _telemetry_visible


func set_peer_id(peer_id: int) -> void:
	_peer_id = peer_id
	_refresh_top_line()


func set_zone_state(floor_id: String, layer_id: String, level: int) -> void:
	_floor_id = floor_id
	_layer_id = layer_id
	_level = level
	_refresh_top_line()


func set_party_state(party_id: int, member_ids: Array[int]) -> void:
	if _party_line != null:
		if party_id > 0:
			_party_line.text = "Party #%d %s" % [party_id, str(member_ids)]
		else:
			_party_line.text = "Party: Solo"


func show_notice(message: String, is_error: bool) -> void:
	if _notice_label == null or _notice_center == null:
		return
	var accent: Color = UiThemeFactory.COL_DANGER if is_error else UiThemeFactory.COL_EMERALD
	_notice_label.text = message
	_notice_label.modulate = accent
	if _notice_banner != null:
		_notice_banner.add_theme_stylebox_override(
			&"panel",
			UiThemeFactory.make_box(Color(0.04, 0.05, 0.08, 0.90), Color(accent.r, accent.g, accent.b, 0.85), 1, 5, 14, 5)
		)
	_notice_center.visible = true
	_notice_timer = NOTICE_DURATION_SEC


func _refresh_top_line() -> void:
	if _top_line != null:
		_top_line.text = "P%d  |  %s::%s  |  Lv %d" % [_peer_id, _floor_id, _layer_id, _level]

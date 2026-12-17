class_name DevDebugOverlay
extends CanvasLayer
## Decluttered client-only viewport overlay (Slice 0.6b).
## Displays transient server notice banners, a subtle [Esc] Menu | [F3] Telemetry hint,
## and an optional F3-toggleable compact telemetry readout (hidden by default).
## All testing buttons now live cleanly inside SystemMenu -> Dev Tools.

const NOTICE_DURATION_SEC: float = 4.5
const PERF_UI_REFRESH_SEC: float = 0.25
const PERF_WINDOW_SEC: float = 2.0
const SPIKE_THRESHOLD_MS: float = 12.0

## Temporary dev-only per-frame spike profiling (strictly gated behind F3 visibility; zero cost when closed).
static var perf_spike_logging_enabled: bool = false
static var _frame_phys_steps: int = 0
static var _frame_world_usec: int = 0
static var _frame_reconciled: int = 0
static var _frame_atmo_usec: int = 0
static var _frame_hud_usec: int = 0


static func record_physics_step() -> void:
	_frame_phys_steps += 1


static func record_client_world_usec(usec: int) -> void:
	_frame_world_usec += usec


static func record_reconciled() -> void:
	_frame_reconciled += 1


static func record_atmosphere_usec(usec: int) -> void:
	_frame_atmo_usec += usec


static func record_hud_usec(usec: int) -> void:
	_frame_hud_usec += usec


static func _reset_frame_counters() -> void:
	_frame_phys_steps = 0
	_frame_world_usec = 0
	_frame_reconciled = 0
	_frame_atmo_usec = 0
	_frame_hud_usec = 0

@onready var _telemetry_panel: Control = $TelemetryPanel
@onready var _top_line: Label = $TelemetryPanel/VBox/TopLine
@onready var _party_line: Label = $TelemetryPanel/VBox/PartyLine
@onready var _perf_line_1: Label = get_node_or_null("TelemetryPanel/VBox/PerfLine1") as Label
@onready var _perf_line_2: Label = get_node_or_null("TelemetryPanel/VBox/PerfLine2") as Label
@onready var _menu_hint: Label = $MenuHintLabel
@onready var _notice_center: CenterContainer = $NoticeCenter
@onready var _notice_banner: PanelContainer = $NoticeCenter/NoticeBanner
@onready var _notice_label: Label = $NoticeCenter/NoticeBanner/NoticeLabel

var _session: NetworkSession = null
var _peer_id: int = 0
var _floor_id: String = "-"
var _layer_id: String = "-"
var _level: int = 1
var _notice_timer: float = 0.0
var _telemetry_visible: bool = false

# Rolling 2-second frame-time buffer (allocated once; completely idle when F3 telemetry is hidden).
var _sample_ms: PackedFloat32Array = PackedFloat32Array()
var _sample_age: PackedFloat32Array = PackedFloat32Array()
var _sample_count: int = 0
var _perf_refresh_timer: float = 0.0


func _ready() -> void:
	# Run at end of render frame (after FollowCamera -10, CombatHud 0, FloorAtmosphereLayer 100) for accurate per-frame spike breakdown.
	process_priority = 200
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
	_sample_ms.resize(256)
	_sample_age.resize(256)


func bind_session(session: NetworkSession) -> void:
	_session = session


func _process(delta: float) -> void:
	if _notice_timer > 0.0:
		_notice_timer = maxf(0.0, _notice_timer - delta)
		if _notice_timer <= 0.0 and _notice_center != null:
			_notice_center.visible = false

	# Zero overhead when F3 telemetry is hidden.
	if not _telemetry_visible or not visible:
		if perf_spike_logging_enabled:
			perf_spike_logging_enabled = false
			_reset_frame_counters()
		return

	var frame_ms: float = delta * 1000.0
	var now_sec: float = float(Time.get_ticks_msec()) * 0.001
	var idx: int = _sample_count % 256
	_sample_ms[idx] = frame_ms
	_sample_age[idx] = now_sec
	_sample_count += 1

	if frame_ms > SPIKE_THRESHOLD_MS:
		var phys_ms: float = Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		var draw_calls: int = int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		var active_lights: int = _get_active_light_count()
		print("[PERF SPIKE] delta=%.1fms | phys=%.2fms (steps=%d) | world=%.2fms (recon=%d) | atmo=%.2fms | hud=%.2fms | draws=%d | lights=%d" % [
			frame_ms,
			phys_ms,
			_frame_phys_steps,
			float(_frame_world_usec) * 0.001,
			_frame_reconciled,
			float(_frame_atmo_usec) * 0.001,
			float(_frame_hud_usec) * 0.001,
			draw_calls,
			active_lights,
		])
	_reset_frame_counters()

	_perf_refresh_timer -= delta
	if _perf_refresh_timer <= 0.0:
		_perf_refresh_timer = PERF_UI_REFRESH_SEC
		_refresh_perf_lines(now_sec)


func _get_active_light_count() -> int:
	if _session != null:
		var cw: ClientWorldController = _session.get_client_world()
		if cw != null:
			return cw.get_active_light_count()
	return 0


func _refresh_perf_lines(now_sec: float) -> void:
	var n: int = mini(_sample_count, 256)
	var sum_ms: float = 0.0
	var max_ms: float = 0.0
	var valid_n: int = 0
	for i: int in range(n):
		if now_sec - _sample_age[i] <= PERF_WINDOW_SEC:
			var ms: float = _sample_ms[i]
			sum_ms += ms
			if ms > max_ms:
				max_ms = ms
			valid_n += 1
	var avg_ms: float = (sum_ms / float(valid_n)) if valid_n > 0 else 0.0
	var fps: int = int(Engine.get_frames_per_second())
	var phys_ms: float = Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	var draw_calls: int = int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	var active_lights: int = _get_active_light_count()

	if _perf_line_1 != null:
		_perf_line_1.text = "FPS: %d  |  Avg: %.1fms  |  Max(2s): %.1fms" % [fps, avg_ms, max_ms]
		if max_ms >= 33.0:
			_perf_line_1.modulate = UiThemeFactory.COL_DANGER
		elif max_ms >= 20.0:
			_perf_line_1.modulate = UiThemeFactory.COL_AMBER
		else:
			_perf_line_1.modulate = UiThemeFactory.COL_EMERALD
	if _perf_line_2 != null:
		_perf_line_2.text = "Phys: %.2fms  |  Draws: %d  |  Lights: %d" % [phys_ms, draw_calls, active_lights]


func set_telemetry_visible(shown: bool) -> void:
	_telemetry_visible = shown
	perf_spike_logging_enabled = shown and visible
	_reset_frame_counters()
	if _telemetry_panel != null:
		_telemetry_panel.visible = _telemetry_visible
	if _telemetry_visible:
		_sample_count = 0
		_perf_refresh_timer = 0.0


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

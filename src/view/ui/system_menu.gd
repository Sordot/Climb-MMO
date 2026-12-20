class_name SystemMenu
extends CanvasLayer
## Client-only System Menu toggled via Esc when no gameplay panel is open (Slice 0.6b).
## Houses the Audio Settings mixer (Master / SFX / Ambience persisted to user://client_settings.cfg)
## and the Dev Tools tab (keeping the gameplay viewport completely uncluttered).
## Opening this menu suppresses combat inputs without pausing network simulation.

signal level_up_requested()
signal party_toggle_requested()
signal class_switch_requested()
signal race_switch_requested()
signal bot_toggle_requested()
signal god_mode_toggle_requested()
signal clear_lockouts_requested()
signal damage_boss_half_requested()
signal tp_echoing_floor2_requested()
signal tp_obsidian_floor3_requested()
signal tp_floor2_requested()
signal telemetry_toggle_requested()
signal closed()

var _audio_manager: CombatAudioManager = null
var _syncing_ui: bool = false
var _current_class_id: String = "knight"
var _current_race_id: String = "human"

@onready var _bot_audio_note: Label = $Center/Panel/VBox/Tabs/Audio/BotAudioNote
@onready var _master_slider: HSlider = $Center/Panel/VBox/Tabs/Audio/MasterRow/MasterSlider
@onready var _master_pct: Label = $Center/Panel/VBox/Tabs/Audio/MasterRow/MasterPct
@onready var _master_mute: CheckBox = $Center/Panel/VBox/Tabs/Audio/MasterRow/MasterMute
@onready var _sfx_slider: HSlider = $Center/Panel/VBox/Tabs/Audio/SfxRow/SfxSlider
@onready var _sfx_pct: Label = $Center/Panel/VBox/Tabs/Audio/SfxRow/SfxPct
@onready var _sfx_mute: CheckBox = $Center/Panel/VBox/Tabs/Audio/SfxRow/SfxMute
@onready var _move_slider: HSlider = $Center/Panel/VBox/Tabs/Audio/MoveRow/MoveSlider
@onready var _move_pct: Label = $Center/Panel/VBox/Tabs/Audio/MoveRow/MovePct
@onready var _move_mute: CheckBox = $Center/Panel/VBox/Tabs/Audio/MoveRow/MoveMute
@onready var _amb_slider: HSlider = $Center/Panel/VBox/Tabs/Audio/AmbRow/AmbSlider
@onready var _amb_pct: Label = $Center/Panel/VBox/Tabs/Audio/AmbRow/AmbPct
@onready var _amb_mute: CheckBox = $Center/Panel/VBox/Tabs/Audio/AmbRow/AmbMute

@onready var _dev_status_label: Label = $Center/Panel/VBox/Tabs/DevTools/StatusLabel
@onready var _level_up_btn: Button = $Center/Panel/VBox/Tabs/DevTools/Row1/LevelUpButton
@onready var _party_btn: Button = $Center/Panel/VBox/Tabs/DevTools/Row1/PartyToggleButton
@onready var _class_btn: Button = $Center/Panel/VBox/Tabs/DevTools/ClassSwitchButton
@onready var _race_btn: Button = $Center/Panel/VBox/Tabs/DevTools/RaceSwitchButton
@onready var _bot_btn: Button = $Center/Panel/VBox/Tabs/DevTools/Row2/BotToggleButton
@onready var _god_btn: Button = $Center/Panel/VBox/Tabs/DevTools/Row2/GodModeButton
@onready var _lockout_btn: Button = $Center/Panel/VBox/Tabs/DevTools/Row3/ClearLockoutButton
@onready var _dmg_boss_btn: Button = $Center/Panel/VBox/Tabs/DevTools/Row3/DamageBossButton
@onready var _tp_echoing_floor2_btn: Button = $Center/Panel/VBox/Tabs/DevTools/Row4/TpEchoingFloor2Button
@onready var _tp_obsidian_floor3_btn: Button = $Center/Panel/VBox/Tabs/DevTools/Row4/TpObsidianFloor3Button
@onready var _tp_floor2_btn: Button = $Center/Panel/VBox/Tabs/DevTools/Row4/TpFloor2Button
@onready var _telemetry_btn: Button = $Center/Panel/VBox/Tabs/DevTools/TelemetryButton
@onready var _resume_btn: Button = $Center/Panel/VBox/ResumeButton


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		visible = false
		return

	visible = false
	UiThemeFactory.apply_theme(self)
	for ctrl: Control in [
		_master_slider, _master_mute, _sfx_slider, _sfx_mute, _move_slider, _move_mute, _amb_slider, _amb_mute,
		_level_up_btn, _party_btn, _class_btn, _race_btn, _bot_btn, _god_btn,
		_lockout_btn, _dmg_boss_btn, _tp_echoing_floor2_btn, _tp_obsidian_floor3_btn, _tp_floor2_btn, _telemetry_btn, _resume_btn,
	]:
		if ctrl != null:
			ctrl.focus_mode = Control.FOCUS_NONE

	_master_slider.value_changed.connect(_on_master_slider_changed)
	_master_slider.drag_ended.connect(_on_sfx_drag_ended)
	_master_mute.toggled.connect(_on_master_mute_toggled)
	_sfx_slider.value_changed.connect(_on_sfx_slider_changed)
	_sfx_slider.drag_ended.connect(_on_sfx_drag_ended)
	_sfx_mute.toggled.connect(_on_sfx_mute_toggled)
	_move_slider.value_changed.connect(_on_move_slider_changed)
	_move_mute.toggled.connect(_on_move_mute_toggled)
	_amb_slider.value_changed.connect(_on_amb_slider_changed)
	_amb_mute.toggled.connect(_on_amb_mute_toggled)

	_level_up_btn.pressed.connect(func() -> void: _level_up_btn.release_focus(); level_up_requested.emit())
	_party_btn.pressed.connect(func() -> void: _party_btn.release_focus(); party_toggle_requested.emit())
	_class_btn.pressed.connect(func() -> void: _class_btn.release_focus(); class_switch_requested.emit())
	if _race_btn != null:
		_race_btn.pressed.connect(func() -> void: _race_btn.release_focus(); race_switch_requested.emit())
	_bot_btn.pressed.connect(func() -> void: _bot_btn.release_focus(); bot_toggle_requested.emit())
	_god_btn.pressed.connect(func() -> void: _god_btn.release_focus(); god_mode_toggle_requested.emit())
	_lockout_btn.pressed.connect(func() -> void: _lockout_btn.release_focus(); clear_lockouts_requested.emit())
	_dmg_boss_btn.pressed.connect(func() -> void: _dmg_boss_btn.release_focus(); damage_boss_half_requested.emit())
	if _tp_echoing_floor2_btn != null:
		_tp_echoing_floor2_btn.pressed.connect(func() -> void: _tp_echoing_floor2_btn.release_focus(); tp_echoing_floor2_requested.emit())
	if _tp_obsidian_floor3_btn != null:
		_tp_obsidian_floor3_btn.pressed.connect(func() -> void: _tp_obsidian_floor3_btn.release_focus(); tp_obsidian_floor3_requested.emit())
	_tp_floor2_btn.pressed.connect(func() -> void: _tp_floor2_btn.release_focus(); tp_floor2_requested.emit())
	_telemetry_btn.pressed.connect(func() -> void: _telemetry_btn.release_focus(); telemetry_toggle_requested.emit())
	_resume_btn.pressed.connect(_on_resume_pressed)


func bind_audio_manager(manager: CombatAudioManager) -> void:
	_audio_manager = manager
	refresh_audio_controls()


func refresh_audio_controls() -> void:
	if _audio_manager == null or _master_slider == null:
		return
	_syncing_ui = true
	var cfg: Dictionary = _audio_manager.export_audio_settings()
	var m_pct: int = int(roundf(float(cfg["master_volume"]) * 100.0))
	var s_pct: int = int(roundf(float(cfg["sfx_volume"]) * 100.0))
	var mv_pct: int = int(roundf(float(cfg.get("movement_volume", 1.0)) * 100.0))
	var a_pct: int = int(roundf(float(cfg["ambience_volume"]) * 100.0))

	_master_slider.value = float(m_pct)
	_master_pct.text = "%d%%" % m_pct
	_master_mute.button_pressed = bool(cfg["master_muted"])

	_sfx_slider.value = float(s_pct)
	_sfx_pct.text = "%d%%" % s_pct
	_sfx_mute.button_pressed = bool(cfg["sfx_muted"])

	_move_slider.value = float(mv_pct)
	_move_pct.text = "%d%%" % mv_pct
	_move_mute.button_pressed = bool(cfg.get("movement_muted", false))

	_amb_slider.value = float(a_pct)
	_amb_pct.text = "%d%%" % a_pct
	_amb_mute.button_pressed = bool(cfg["ambience_muted"])

	_bot_audio_note.visible = bool(cfg["bot_force_muted"])
	_syncing_ui = false


func set_dev_status(peer_id: int, floor_id: String, layer_id: String, level: int, party_id: int, member_ids: Array[int]) -> void:
	if _dev_status_label != null:
		var party_str: String = "Party #%d %s" % [party_id, str(member_ids)] if party_id > 0 else "Solo"
		_dev_status_label.text = "P%d  |  %s::%s  |  Lv %d  |  %s" % [peer_id, floor_id, layer_id, level, party_str]
	if _party_btn != null:
		_party_btn.text = "Leave Party" if party_id > 0 else "Party Up"


func set_class_id(class_id: String) -> void:
	_current_class_id = class_id.to_lower() if not class_id.is_empty() else "knight"
	_refresh_class_race_buttons()


func set_race_id(race_id: String) -> void:
	_current_race_id = race_id.to_lower() if not race_id.is_empty() else "human"
	_refresh_class_race_buttons()


func _refresh_class_race_buttons() -> void:
	if _class_btn != null:
		var allowed: PackedStringArray = RaceRegistry.get_allowed_classes(_current_race_id)
		var next_cls: String = RaceRegistry.get_next_allowed_class(_current_race_id, _current_class_id)
		_class_btn.text = "Switch Class (%s -> %s) [%d for %s]" % [
			_current_class_id.capitalize(),
			next_cls.capitalize(),
			allowed.size(),
			RaceRegistry.get_display_name(_current_race_id),
		]
	if _race_btn != null:
		var idx: int = NetworkSession.RACE_CYCLE.find(_current_race_id)
		if idx < 0:
			idx = 0
		var next_id: String = NetworkSession.RACE_CYCLE[(idx + 1) % NetworkSession.RACE_CYCLE.size()]
		_race_btn.text = "Switch Race (%s -> %s)" % [
			RaceRegistry.get_display_name(_current_race_id),
			RaceRegistry.get_display_name(next_id),
		]


func set_bot_enabled(enabled: bool) -> void:
	if _bot_btn != null:
		_bot_btn.text = "Auto-Pilot: ON" if enabled else "Auto-Pilot: OFF"
		_bot_btn.modulate = Color(0.45, 0.96, 0.62, 1.0) if enabled else Color.WHITE


func set_god_mode_enabled(enabled: bool) -> void:
	if _god_btn != null:
		_god_btn.text = "God Mode: ON" if enabled else "God Mode: OFF"
		_god_btn.modulate = Color(1.0, 0.85, 0.35, 1.0) if enabled else Color.WHITE


func set_telemetry_visible(shown: bool) -> void:
	if _telemetry_btn != null:
		_telemetry_btn.text = "Telemetry (F3): ON" if shown else "Telemetry (F3): OFF"
		_telemetry_btn.modulate = Color(0.48, 0.92, 1.0, 1.0) if shown else Color.WHITE


func _on_master_slider_changed(value: float) -> void:
	_master_pct.text = "%d%%" % int(roundf(value))
	if not _syncing_ui and _audio_manager != null:
		_audio_manager.set_master_volume(value / 100.0)


func _on_master_mute_toggled(pressed: bool) -> void:
	if not _syncing_ui and _audio_manager != null:
		_audio_manager.set_master_muted(pressed)


func _on_sfx_slider_changed(value: float) -> void:
	_sfx_pct.text = "%d%%" % int(roundf(value))
	if not _syncing_ui and _audio_manager != null:
		_audio_manager.set_sfx_volume(value / 100.0)


func _on_sfx_mute_toggled(pressed: bool) -> void:
	if not _syncing_ui and _audio_manager != null:
		_audio_manager.set_sfx_muted(pressed)


func _on_sfx_drag_ended(value_changed: bool) -> void:
	if value_changed and not _syncing_ui and _audio_manager != null:
		_audio_manager.play_preview_sfx("gather_mine")


func _on_move_slider_changed(value: float) -> void:
	_move_pct.text = "%d%%" % int(roundf(value))
	if not _syncing_ui and _audio_manager != null:
		_audio_manager.set_movement_volume(value / 100.0)


func _on_move_mute_toggled(pressed: bool) -> void:
	if not _syncing_ui and _audio_manager != null:
		_audio_manager.set_movement_muted(pressed)


func _on_amb_slider_changed(value: float) -> void:
	_amb_pct.text = "%d%%" % int(roundf(value))
	if not _syncing_ui and _audio_manager != null:
		_audio_manager.set_ambience_volume(value / 100.0)


func _on_amb_mute_toggled(pressed: bool) -> void:
	if not _syncing_ui and _audio_manager != null:
		_audio_manager.set_ambience_muted(pressed)


func _on_resume_pressed() -> void:
	_resume_btn.release_focus()
	visible = false
	closed.emit()

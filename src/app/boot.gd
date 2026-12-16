class_name Boot
extends Node
## Slice 0.2 App Bootstrapper & Dev Launcher.
## Supports:
##   - Headless / CLI server:  --headless --server [--port=7777]
##   - Windowed CLI server:    --server [--port=7777]
##   - Auto-join CLI client:   --client [--host=127.0.0.1] [--port=7777]
##   - Interactive Dev Launcher UI when launched without --server or --client.

const CLIENT_RETRY_INTERVAL_SEC: float = 0.5
const CLIENT_MAX_RETRIES: int = 10

@onready var _session: NetworkSession = $NetworkSession
@onready var _ui_layer: CanvasLayer = $UILayer
@onready var _launcher_panel: Control = $UILayer/LauncherCenter
@onready var _host_input: LineEdit = $UILayer/LauncherCenter/Panel/VBox/AddressRow/HostInput
@onready var _port_input: LineEdit = $UILayer/LauncherCenter/Panel/VBox/AddressRow/PortInput
@onready var _host_button: Button = $UILayer/LauncherCenter/Panel/VBox/ButtonRow/HostServerButton
@onready var _join_button: Button = $UILayer/LauncherCenter/Panel/VBox/ButtonRow/JoinClientButton
@onready var _status_label: Label = $UILayer/LauncherCenter/Panel/VBox/StatusLabel
@onready var _server_telemetry_panel: Control = $UILayer/ServerTelemetryMargin
@onready var _server_telemetry_label: Label = $UILayer/ServerTelemetryMargin/Panel/TelemetryLabel
@onready var _debug_overlay: DevDebugOverlay = $DevDebugOverlay
@onready var _combat_hud: CombatHud = $CombatHud
@onready var _inventory_panel: InventoryPanel = $InventoryPanel
@onready var _vendor_panel: VendorPanel = $VendorPanel
@onready var _map_overlay: FloorMapOverlay = $FloorMapOverlay
@onready var _crafting_panel: CraftingPanel = $CraftingPanel
@onready var _talent_panel: TalentPanel = $TalentPanel

var _is_headless: bool = false
var _auto_client_mode: bool = false
var _cli_bot_enabled: bool = false
var _cli_class_id: String = ""
var _audio_manager: CombatAudioManager = null
var _target_host: String = "127.0.0.1"
var _target_port: int = NetworkSession.DEFAULT_PORT
var _retry_count: int = 0
var _retry_timer: float = 0.0
var _waiting_for_retry: bool = false


func _ready() -> void:
	_is_headless = DisplayServer.get_name() == "headless"

	_session.server_started.connect(_on_server_started)
	_session.client_connected.connect(_on_client_connected)
	_session.client_disconnected.connect(_on_client_disconnected)
	_session.local_zone_updated.connect(_on_local_zone_updated)
	_session.local_party_updated.connect(_on_local_party_updated)
	_session.local_class_updated.connect(_on_local_class_updated)
	_session.local_combat_snapshot_updated.connect(_on_local_combat_snapshot_updated)
	_session.local_boss_snapshot_updated.connect(_on_local_boss_snapshot_updated)
	_session.local_god_mode_updated.connect(_on_local_god_mode_updated)
	_session.local_inventory_updated.connect(_on_local_inventory_updated)
	_session.local_professions_updated.connect(_on_local_professions_updated)
	_session.local_talents_updated.connect(_on_local_talents_updated)
	_session.local_fog_updated.connect(_on_local_fog_updated)
	_session.local_party_pins_updated.connect(_on_local_party_pins_updated)
	_session.vendor_opened.connect(_on_vendor_opened)
	_session.vendor_closed.connect(_on_vendor_closed)
	_session.server_notice_received.connect(_on_server_notice_received)
	_session.server_telemetry_updated.connect(_on_server_telemetry_updated)

	if _is_headless:
		for node: Node in [_ui_layer, _debug_overlay, _combat_hud, _inventory_panel, _vendor_panel, _map_overlay, _crafting_panel, _talent_panel]:
			if is_instance_valid(node):
				node.queue_free()
	else:
		_host_button.pressed.connect(_on_host_button_pressed)
		_join_button.pressed.connect(_on_join_button_pressed)
		_debug_overlay.level_up_requested.connect(_session.request_dev_level_up)
		_debug_overlay.party_toggle_requested.connect(_session.request_party_toggle)
		_debug_overlay.class_switch_requested.connect(_session.request_class_switch)
		_debug_overlay.bot_toggle_requested.connect(_on_bot_toggle_requested)
		_debug_overlay.god_mode_toggle_requested.connect(_session.request_dev_toggle_god_mode)
		_debug_overlay.clear_lockouts_requested.connect(_session.request_dev_clear_lockouts)
		_debug_overlay.damage_boss_half_requested.connect(_session.request_dev_damage_boss_half)
		_debug_overlay.tp_floor2_requested.connect(_session.request_dev_tp_floor2)
		_debug_overlay.audio_mute_toggle_requested.connect(_on_audio_mute_toggle_requested)
		_audio_manager = CombatAudioManager.new()
		_audio_manager.name = "CombatAudioManager"
		add_child(_audio_manager)
		_session.set_audio_manager(_audio_manager)
		_combat_hud.toggle_inventory_requested.connect(_toggle_inventory_panel)
		_combat_hud.toggle_map_requested.connect(_toggle_map_overlay)
		_combat_hud.toggle_crafting_requested.connect(_toggle_crafting_panel)
		_combat_hud.toggle_talents_requested.connect(_toggle_talent_panel)
		_inventory_panel.equip_requested.connect(_session.request_equip_item)
		_inventory_panel.unequip_requested.connect(_session.request_unequip_slot)
		_inventory_panel.use_potion_requested.connect(_session.request_use_potion)
		_vendor_panel.repair_all_requested.connect(_session.request_vendor_repair)
		_vendor_panel.buy_item_requested.connect(_session.request_vendor_buy)
		_vendor_panel.sell_item_requested.connect(_session.request_vendor_sell)
		_crafting_panel.craft_requested.connect(_session.request_craft_recipe)
		_talent_panel.learn_talent_requested.connect(_session.request_learn_talent)
		_talent_panel.reset_talents_requested.connect(_session.request_reset_talents)
		_map_overlay.bind_session(_session)
		for panel_layer: CanvasLayer in [_inventory_panel, _vendor_panel, _map_overlay, _crafting_panel, _talent_panel]:
			panel_layer.visibility_changed.connect(_sync_ui_combat_block)
		_sync_ui_combat_block()
		_server_telemetry_panel.visible = false

	var args: Dictionary = _parse_cli_args()
	_target_host = str(args["host"])
	_target_port = int(args["port"])
	_cli_bot_enabled = bool(args["bot"])
	_cli_class_id = str(args["class_id"])

	if not _is_headless:
		_host_input.text = _target_host
		_port_input.text = str(_target_port)

	if bool(args["server"]) or _is_headless:
		_launch_server(_target_port)
	elif bool(args["client"]):
		_auto_client_mode = true
		_launch_client(_target_host, _target_port)


func _unhandled_input(event: InputEvent) -> void:
	if _is_headless or not _session.is_client_mode:
		return
	if event.is_action_pressed(&"toggle_inventory"):
		_toggle_inventory_panel()
	elif event.is_action_pressed(&"toggle_map"):
		_toggle_map_overlay()
	elif event.is_action_pressed(&"toggle_crafting"):
		_toggle_crafting_panel()
	elif event.is_action_pressed(&"toggle_talents"):
		_toggle_talent_panel()
	elif event.is_action_pressed(&"ui_cancel"):
		_close_all_panels()


func _toggle_inventory_panel() -> void:
	if is_instance_valid(_inventory_panel):
		_inventory_panel.visible = not _inventory_panel.visible


func _toggle_map_overlay() -> void:
	if is_instance_valid(_map_overlay):
		_map_overlay.visible = not _map_overlay.visible


func _toggle_crafting_panel() -> void:
	if is_instance_valid(_crafting_panel):
		_crafting_panel.visible = not _crafting_panel.visible


func _toggle_talent_panel() -> void:
	if is_instance_valid(_talent_panel):
		_talent_panel.visible = not _talent_panel.visible


func _close_all_panels() -> void:
	if is_instance_valid(_vendor_panel) and _vendor_panel.visible:
		_vendor_panel.close_panel()
	if is_instance_valid(_inventory_panel):
		_inventory_panel.visible = false
	if is_instance_valid(_map_overlay):
		_map_overlay.visible = false
	if is_instance_valid(_crafting_panel):
		_crafting_panel.visible = false
	if is_instance_valid(_talent_panel):
		_talent_panel.visible = false
	_sync_ui_combat_block()


func _sync_ui_combat_block() -> void:
	if _is_headless or _session == null:
		return
	var any_open: bool = (
		(is_instance_valid(_map_overlay) and _map_overlay.visible)
		or (is_instance_valid(_crafting_panel) and _crafting_panel.visible)
		or (is_instance_valid(_talent_panel) and _talent_panel.visible)
		or (is_instance_valid(_vendor_panel) and _vendor_panel.visible)
		or (is_instance_valid(_inventory_panel) and _inventory_panel.visible)
	)
	_session.set_ui_skills_blocked(any_open)


func _process(delta: float) -> void:
	if not _waiting_for_retry:
		return
	_retry_timer -= delta
	if _retry_timer <= 0.0:
		_waiting_for_retry = false
		_launch_client(_target_host, _target_port)


func _parse_cli_args() -> Dictionary:
	var combined: PackedStringArray = OS.get_cmdline_args()
	combined.append_array(OS.get_cmdline_user_args())

	var is_server: bool = false
	var is_client: bool = false
	var bot_enabled: bool = false
	var class_id: String = ""
	var host: String = "127.0.0.1"
	var port: int = NetworkSession.DEFAULT_PORT

	for raw_arg: String in combined:
		var arg: String = raw_arg.strip_edges()
		if arg == "--server":
			is_server = true
		elif arg == "--client":
			is_client = true
		elif arg == "--bot":
			bot_enabled = true
		elif arg.begins_with("--class="):
			var parsed_cls: String = arg.trim_prefix("--class=").to_lower()
			if NetworkSession.CLASS_CYCLE.has(parsed_cls):
				class_id = parsed_cls
		elif arg.begins_with("--host="):
			host = arg.trim_prefix("--host=")
		elif arg.begins_with("--port="):
			var parsed_port: int = int(arg.trim_prefix("--port="))
			if parsed_port > 0 and parsed_port <= 65535:
				port = parsed_port

	return {
		"server": is_server,
		"client": is_client,
		"bot": bot_enabled,
		"class_id": class_id,
		"host": host,
		"port": port,
	}


func _launch_server(port: int) -> void:
	var err: Error = _session.start_server(port)
	if err != OK:
		if not _is_headless and _status_label != null:
			_status_label.text = "Failed to bind port %d (err %d)" % [port, err]
		return

	if not _is_headless:
		_launcher_panel.visible = false
		_server_telemetry_panel.visible = true
		_debug_overlay.visible = false
		_combat_hud.visible = false
		DisplayServer.window_set_title("Climb MMO — Authoritative Server (:%d)" % port)


func _launch_client(host: String, port: int) -> void:
	if not _is_headless and _status_label != null:
		_status_label.text = "Connecting to %s:%d..." % [host, port]
	var err: Error = _session.start_client(host, port)
	if err != OK and not _is_headless and _status_label != null:
		_status_label.text = "Failed to start client (err %d)" % err


func _on_host_button_pressed() -> void:
	var port: int = int(_port_input.text) if _port_input.text.is_valid_int() else NetworkSession.DEFAULT_PORT
	_launch_server(port)


func _on_join_button_pressed() -> void:
	_auto_client_mode = false
	_target_host = _host_input.text.strip_edges()
	if _target_host.is_empty():
		_target_host = "127.0.0.1"
	_target_port = int(_port_input.text) if _port_input.text.is_valid_int() else NetworkSession.DEFAULT_PORT
	_launch_client(_target_host, _target_port)


func _on_server_started(_port: int) -> void:
	pass


func _on_client_connected(peer_id: int) -> void:
	_retry_count = 0
	_waiting_for_retry = false
	if _is_headless:
		return
	_launcher_panel.visible = false
	_server_telemetry_panel.visible = false
	_debug_overlay.visible = true
	_combat_hud.visible = true
	_debug_overlay.set_peer_id(peer_id)
	_combat_hud.set_local_peer_id(peer_id)
	var bot_suffix: String = " [BOT]" if _cli_bot_enabled else ""
	var cls_suffix: String = " (%s)" % _cli_class_id.capitalize() if not _cli_class_id.is_empty() else ""
	DisplayServer.window_set_title("Climb MMO — Client P%d%s%s" % [peer_id, cls_suffix, bot_suffix])

	if not _cli_class_id.is_empty():
		_session.request_set_class(_cli_class_id)
	if _cli_bot_enabled:
		_session.set_bot_enabled(true)
		_debug_overlay.set_bot_enabled(true)
		if _audio_manager != null:
			_audio_manager.set_muted(true)
		_debug_overlay.set_audio_muted(true)
	else:
		if _audio_manager != null:
			_audio_manager.set_muted(false)
		_debug_overlay.set_audio_muted(false)


func _on_client_disconnected(reason: String) -> void:
	if _is_headless:
		return
	_debug_overlay.visible = false
	_combat_hud.visible = false
	_close_all_panels()
	_launcher_panel.visible = true

	if _auto_client_mode and _retry_count < CLIENT_MAX_RETRIES:
		_retry_count += 1
		_waiting_for_retry = true
		_retry_timer = CLIENT_RETRY_INTERVAL_SEC
		_status_label.text = "%s — retrying (%d/%d)..." % [reason, _retry_count, CLIENT_MAX_RETRIES]
	else:
		_status_label.text = reason


func _on_local_zone_updated(floor_id: String, layer_id: String, level: int) -> void:
	if _is_headless:
		return
	if is_instance_valid(_debug_overlay):
		_debug_overlay.set_zone_state(floor_id, layer_id, level)
	if is_instance_valid(_talent_panel):
		_talent_panel.set_in_hub(layer_id == "hub")


func _on_local_party_updated(party_id: int, member_ids: Array[int]) -> void:
	if not _is_headless and is_instance_valid(_debug_overlay):
		_debug_overlay.set_party_state(party_id, member_ids)


func _on_local_class_updated(class_id: String) -> void:
	if _is_headless:
		return
	if is_instance_valid(_debug_overlay):
		_debug_overlay.set_class_id(class_id)
	if is_instance_valid(_combat_hud):
		_combat_hud.set_class_config(_session.get_class_config(class_id))


func _on_local_combat_snapshot_updated(snap: PlayerSnapshot) -> void:
	if not _is_headless and is_instance_valid(_combat_hud):
		_combat_hud.apply_snapshot(snap)


func _on_local_boss_snapshot_updated(boss_snap: EnemySnapshot) -> void:
	if not _is_headless and is_instance_valid(_combat_hud):
		_combat_hud.apply_boss_snapshot(boss_snap)


func _on_local_god_mode_updated(enabled: bool) -> void:
	if not _is_headless and is_instance_valid(_debug_overlay):
		_debug_overlay.set_god_mode_enabled(enabled)


func _on_bot_toggle_requested() -> void:
	if _session == null:
		return
	var next_state: bool = not _session.is_bot_enabled()
	_session.set_bot_enabled(next_state)
	if is_instance_valid(_debug_overlay):
		_debug_overlay.set_bot_enabled(next_state)
		_debug_overlay.show_notice("Dev Auto-Pilot: %s" % ("ON" if next_state else "OFF"), false)


func _on_audio_mute_toggle_requested() -> void:
	if _audio_manager == null:
		return
	var next_muted: bool = not _audio_manager.is_muted()
	_audio_manager.set_muted(next_muted)
	if is_instance_valid(_debug_overlay):
		_debug_overlay.set_audio_muted(next_muted)
		_debug_overlay.show_notice("Combat Audio: %s" % ("MUTED" if next_muted else "ON"), false)


func _on_local_inventory_updated(payload: Dictionary, repair_cost: int) -> void:
	if _is_headless:
		return
	if is_instance_valid(_inventory_panel):
		_inventory_panel.update_inventory(payload)
	if is_instance_valid(_vendor_panel):
		_vendor_panel.update_inventory(payload, repair_cost)
	if is_instance_valid(_crafting_panel):
		_crafting_panel.update_inventory(payload)


func _on_local_professions_updated(payload: Dictionary) -> void:
	if not _is_headless and is_instance_valid(_crafting_panel):
		_crafting_panel.update_professions(payload)


func _on_local_talents_updated(payload: Dictionary) -> void:
	if not _is_headless and is_instance_valid(_talent_panel):
		_talent_panel.update_talents(payload)


func _on_local_fog_updated(floor_id: String, revealed_chunks: Array) -> void:
	if not _is_headless and is_instance_valid(_map_overlay):
		_map_overlay.add_revealed_chunks(floor_id, revealed_chunks)


func _on_local_party_pins_updated(floor_id: String, pins: Array) -> void:
	if not _is_headless and is_instance_valid(_map_overlay):
		_map_overlay.set_party_pins(floor_id, pins)


func _on_vendor_opened(vendor_name: String, catalog_ids: Array[String], repair_cost: int) -> void:
	if not _is_headless and is_instance_valid(_vendor_panel):
		_vendor_panel.open_vendor(vendor_name, catalog_ids, repair_cost)


func _on_vendor_closed() -> void:
	if not _is_headless and is_instance_valid(_vendor_panel):
		_vendor_panel.close_panel()


func _on_server_notice_received(message: String, is_error: bool) -> void:
	if not _is_headless and is_instance_valid(_debug_overlay):
		_debug_overlay.show_notice(message, is_error)


func _on_server_telemetry_updated(summary_text: String) -> void:
	if not _is_headless and is_instance_valid(_server_telemetry_label):
		_server_telemetry_label.text = summary_text

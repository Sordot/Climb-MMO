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
@onready var _character_sheet_panel: CharacterSheetPanel = $CharacterSheetPanel
@onready var _talent_panel: TalentPanel = $TalentPanel
@onready var _system_menu: SystemMenu = $SystemMenu
@onready var _tooltip_overlay: TooltipOverlay = $TooltipOverlay
@onready var _peer_context_menu: PeerContextMenu = $PeerContextMenu
@onready var _inspect_panel: InspectPanel = $InspectPanel
@onready var _chat_box: ChatBox = $ChatBox
@onready var _party_frames: PartyFramesHud = $PartyFramesHud
@onready var _trade_panel: TradePanel = $TradePanel
@onready var _bank_panel: BankPanel = $BankPanel
@onready var _loot_toast: LootToastOverlay = $LootToastOverlay
@onready var _zone_banner: ZoneTitleBanner = $ZoneTitleBanner
@onready var _npc_dialogue_panel: NpcDialoguePanel = $NpcDialoguePanel
@onready var _quest_log_panel: QuestLogPanel = $QuestLogPanel
@onready var _quest_tracker_hud: QuestTrackerHud = $QuestTrackerHud

var _is_headless: bool = false
var _auto_client_mode: bool = false
var _cli_bot_enabled: bool = false
var _cli_class_id: String = ""
var _cli_race_id: String = ""
var _audio_manager: CombatAudioManager = null
var _target_host: String = "127.0.0.1"
var _target_port: int = NetworkSession.DEFAULT_PORT
var _retry_count: int = 0
var _retry_timer: float = 0.0
var _waiting_for_retry: bool = false
var _cached_peer_id: int = 0
var _cached_floor_id: String = "-"
var _cached_layer_id: String = "-"
var _cached_level: int = 1
var _cached_party_id: int = 0
var _cached_party_members: Array[int] = []
var _inventory_seeded: bool = false
var _known_owned_counts: Dictionary = {}
var _known_equipped_ids: Dictionary = {}
var _known_gold: int = -1
var _talents_seeded: bool = false
var _known_talent_total: int = 0
var _pending_ui_action: String = ""
var _pending_ui_action_msec: int = 0
var _boss_slain_bound_world: ClientWorldController = null
var _cached_quests_payload: Dictionary = {}
var _last_inventory_payload: Dictionary = {}
var _tracked_quest_ids: Array[String] = []
var _known_active_quest_ids: Dictionary = {}
var _user_cleared_all_quest_pins: bool = false
var _destroy_modal: DestroyItemConfirmModal = null


func _ready() -> void:
	_is_headless = DisplayServer.get_name() == "headless"

	_session.server_started.connect(_on_server_started)
	_session.client_connected.connect(_on_client_connected)
	_session.client_disconnected.connect(_on_client_disconnected)
	_session.local_zone_updated.connect(_on_local_zone_updated)
	_session.local_party_updated.connect(_on_local_party_updated)
	_session.local_class_updated.connect(_on_local_class_updated)
	_session.local_race_updated.connect(_on_local_race_updated)
	_session.local_combat_snapshot_updated.connect(_on_local_combat_snapshot_updated)
	_session.local_boss_snapshot_updated.connect(_on_local_boss_snapshot_updated)
	_session.local_god_mode_updated.connect(_on_local_god_mode_updated)
	_session.local_inventory_updated.connect(_on_local_inventory_updated)
	_session.local_utility_cooldowns_updated.connect(_on_local_utility_cooldowns_updated)
	_session.local_professions_updated.connect(_on_local_professions_updated)
	_session.local_talents_updated.connect(_on_local_talents_updated)
	_session.local_fog_updated.connect(_on_local_fog_updated)
	_session.local_all_fog_updated.connect(_on_local_all_fog_updated)
	_session.local_party_pins_updated.connect(_on_local_party_pins_updated)
	_session.local_all_party_pins_updated.connect(_on_local_all_party_pins_updated)
	_session.local_discovered_landmarks_updated.connect(_on_local_discovered_landmarks_updated)
	_session.vendor_opened.connect(_on_vendor_opened)
	_session.vendor_closed.connect(_on_vendor_closed)
	_session.crafting_station_opened.connect(_on_crafting_station_opened)
	_session.local_nearby_stations_updated.connect(_on_local_nearby_stations_updated)
	_session.bank_opened.connect(_on_bank_opened)
	_session.bank_updated.connect(_on_bank_updated)
	_session.bank_closed.connect(_on_bank_closed)
	_session.local_quests_updated.connect(_on_local_quests_updated)
	_session.npc_dialogue_opened.connect(_on_npc_dialogue_opened)
	_session.npc_dialogue_closed.connect(_on_npc_dialogue_closed)
	_session.quest_event_received.connect(_on_quest_event_received)
	_session.chat_message_received.connect(_on_chat_message_received)
	_session.inspect_result_received.connect(_on_inspect_result_received)
	_session.party_invite_received.connect(_on_party_invite_received)
	_session.party_frames_updated.connect(_on_party_frames_updated)
	_session.trade_request_received.connect(_on_trade_request_received)
	_session.trade_session_updated.connect(_on_trade_session_updated)
	_session.trade_closed.connect(_on_trade_closed)
	_session.server_notice_received.connect(_on_server_notice_received)
	_session.server_telemetry_updated.connect(_on_server_telemetry_updated)

	if _is_headless:
		for node: Node in [
			_ui_layer, _debug_overlay, _combat_hud, _inventory_panel, _vendor_panel,
			_map_overlay, _character_sheet_panel, _talent_panel, _system_menu,
			_tooltip_overlay, _peer_context_menu, _inspect_panel, _chat_box,
			_party_frames, _trade_panel, _bank_panel, _loot_toast, _zone_banner,
			_npc_dialogue_panel, _quest_log_panel, _quest_tracker_hud
		]:
			if is_instance_valid(node):
				node.queue_free()
	else:
		UiThemeFactory.apply_theme(_ui_layer)
		_host_button.pressed.connect(_on_host_button_pressed)
		_join_button.pressed.connect(_on_join_button_pressed)
		_system_menu.level_up_requested.connect(_session.request_dev_level_up)
		_system_menu.party_toggle_requested.connect(_session.request_party_toggle)
		_system_menu.class_switch_requested.connect(_session.request_class_switch)
		_system_menu.race_switch_requested.connect(_session.request_race_switch)
		_system_menu.bot_toggle_requested.connect(_on_bot_toggle_requested)
		_system_menu.god_mode_toggle_requested.connect(_session.request_dev_toggle_god_mode)
		_system_menu.clear_lockouts_requested.connect(_session.request_dev_clear_lockouts)
		_system_menu.damage_boss_half_requested.connect(_session.request_dev_damage_boss_half)
		_system_menu.tp_echoing_floor2_requested.connect(_session.request_dev_tp_echoing_floor2)
		_system_menu.tp_obsidian_floor3_requested.connect(_session.request_dev_tp_obsidian_floor3)
		_system_menu.tp_floor2_requested.connect(_session.request_dev_tp_floor2)
		_system_menu.telemetry_toggle_requested.connect(_toggle_telemetry_overlay)
		_audio_manager = CombatAudioManager.new()
		_audio_manager.name = "CombatAudioManager"
		add_child(_audio_manager)
		_session.set_audio_manager(_audio_manager)
		_system_menu.bind_audio_manager(_audio_manager)
		_combat_hud.toggle_inventory_requested.connect(_toggle_inventory_panel)
		_combat_hud.toggle_map_requested.connect(_toggle_map_overlay)
		_combat_hud.toggle_crafting_requested.connect(_toggle_character_sheet_panel)
		_combat_hud.toggle_talents_requested.connect(_toggle_talent_panel)
		_combat_hud.toggle_quests_requested.connect(_toggle_quest_log_panel)
		_combat_hud.utility_slot_activated.connect(_on_utility_slot_clicked)
		_combat_hud.utility_item_pinned.connect(_on_utility_item_pinned)
		_combat_hud.utility_slot_cleared.connect(_on_utility_slot_cleared)
		_combat_hud.potion_item_pinned.connect(_on_potion_item_pinned)
		_combat_hud.potion_slot_activated.connect(_on_potion_slot_clicked)
		_combat_hud.potion_slot_cleared.connect(_on_potion_slot_cleared)
		_destroy_modal = DestroyItemConfirmModal.new()
		_destroy_modal.name = "DestroyItemConfirmModal"
		add_child(_destroy_modal)
		_destroy_modal.confirm_destroy_requested.connect(_on_confirm_destroy_bag_item)
		_destroy_modal.visibility_changed.connect(_sync_ui_combat_block)
		_npc_dialogue_panel.service_requested.connect(_session.request_npc_service)
		_npc_dialogue_panel.accept_quest_requested.connect(_on_ui_accept_quest_requested)
		_npc_dialogue_panel.complete_quest_requested.connect(_on_ui_complete_quest_requested)
		_quest_log_panel.abandon_quest_requested.connect(_session.request_abandon_quest)
		_quest_log_panel.toggle_track_requested.connect(_on_toggle_track_quest_requested)
		_inventory_panel.equip_requested.connect(_on_ui_equip_requested)
		_inventory_panel.unequip_requested.connect(_on_ui_unequip_requested)
		_inventory_panel.move_bag_slot_requested.connect(_session.request_move_bag_slot)
		_inventory_panel.buy_to_slot_requested.connect(_on_ui_vendor_buy_requested)
		_inventory_panel.destroy_outside_requested.connect(_on_bag_drag_failed_outside)
		_inventory_panel.use_potion_requested.connect(_on_ui_potion_requested)
		_inventory_panel.use_maintenance_kit_requested.connect(_on_ui_maintenance_kit_requested)
		_inventory_panel.use_cooked_meal_requested.connect(_on_ui_cooked_meal_requested)
		_inventory_panel.use_triage_requested.connect(_on_ui_triage_requested)
		_inventory_panel.learn_scroll_requested.connect(_on_ui_learn_scroll_requested)
		_inventory_panel.use_gadget_requested.connect(_on_ui_use_gadget_requested)
		_inventory_panel.pin_utility_item_requested.connect(_on_ui_pin_utility_item_requested)
		_inventory_panel.sell_item_requested.connect(_on_ui_vendor_sell_requested)
		_vendor_panel.repair_all_requested.connect(_on_ui_vendor_repair_requested)
		_vendor_panel.buy_item_requested.connect(_on_ui_vendor_buy_requested)
		_vendor_panel.sell_item_requested.connect(_on_ui_vendor_sell_requested)
		_vendor_panel.sell_drag_rejected.connect(func(reason: String) -> void:
			if is_instance_valid(_debug_overlay):
				_debug_overlay.show_notice(reason, true)
		)
		_vendor_panel.closed.connect(_on_vendor_panel_ui_closed)
		_character_sheet_panel.craft_requested.connect(_on_ui_craft_requested)
		_character_sheet_panel.cancel_craft_requested.connect(_session.request_cancel_craft)
		_talent_panel.learn_talent_requested.connect(_session.request_learn_talent)
		_talent_panel.reset_talents_requested.connect(_session.request_reset_talents)
		_map_overlay.bind_session(_session)
		_debug_overlay.bind_session(_session)
		_chat_box.send_message_requested.connect(_session.request_send_chat)
		_peer_context_menu.inspect_requested.connect(_session.request_inspect_peer)
		_peer_context_menu.invite_party_requested.connect(_session.request_party_invite)
		_peer_context_menu.kick_party_requested.connect(_session.request_party_kick)
		_peer_context_menu.trade_requested.connect(_session.request_trade_initiate)
		_party_frames.member_clicked.connect(_on_party_member_clicked)
		_party_frames.leave_party_requested.connect(_session.request_party_leave)
		_party_frames.party_invite_accepted.connect(_session.request_party_accept)
		_party_frames.party_invite_declined.connect(_session.request_party_decline)
		_party_frames.trade_request_accepted.connect(_session.request_trade_accept)
		_party_frames.trade_request_declined.connect(_session.request_trade_decline)
		_trade_panel.set_offer_item_requested.connect(_session.request_trade_set_item)
		_trade_panel.set_offer_gold_requested.connect(_session.request_trade_set_gold)
		_trade_panel.toggle_lock_requested.connect(_session.request_trade_toggle_lock)
		_trade_panel.confirm_trade_requested.connect(_session.request_trade_confirm)
		_trade_panel.cancel_trade_requested.connect(_session.request_trade_cancel)
		_trade_panel.trade_drag_rejected.connect(func(reason: String) -> void:
			if is_instance_valid(_debug_overlay):
				_debug_overlay.show_notice(reason, true)
		)
		_bank_panel.deposit_item_requested.connect(_on_ui_bank_deposit_item)
		_bank_panel.withdraw_item_requested.connect(_on_ui_bank_withdraw_item)
		_bank_panel.move_bag_slot_requested.connect(_session.request_move_bag_slot)
		_bank_panel.move_bank_slot_requested.connect(_session.request_move_bank_slot)
		_bank_panel.deposit_gold_requested.connect(_session.request_bank_deposit_gold)
		_bank_panel.withdraw_gold_requested.connect(_session.request_bank_withdraw_gold)
		for panel_layer: CanvasLayer in [
			_inventory_panel, _vendor_panel, _map_overlay, _character_sheet_panel, _talent_panel,
			_system_menu, _peer_context_menu, _inspect_panel, _trade_panel, _bank_panel,
			_npc_dialogue_panel, _quest_log_panel
		]:
			panel_layer.visibility_changed.connect(_sync_ui_combat_block)
		_sync_ui_combat_block()
		_server_telemetry_panel.visible = false

	var args: Dictionary = _parse_cli_args()
	_target_host = str(args["host"])
	_target_port = int(args["port"])
	_cli_bot_enabled = bool(args["bot"])
	_cli_class_id = str(args["class_id"])
	_cli_race_id = str(args["race_id"])

	if not _is_headless:
		_host_input.text = _target_host
		_port_input.text = str(_target_port)

	if bool(args["server"]) or _is_headless:
		_launch_server(_target_port)
	elif bool(args["client"]):
		_auto_client_mode = true
		_launch_client(_target_host, _target_port)


func _is_text_input_focused() -> bool:
	var vp: Viewport = get_viewport()
	if vp == null:
		return false
	var focused: Control = vp.gui_get_focus_owner()
	return focused is LineEdit or focused is TextEdit or focused is SpinBox


func _unhandled_input(event: InputEvent) -> void:
	if _is_headless or not _session.is_client_mode:
		return

	# Global Text-Focus Suppression: while typing in Chat, Trade Gold, or Bank Gold, suppress all game hotkeys!
	if _is_text_input_focused():
		if event.is_action_pressed(&"ui_cancel"):
			var f: Control = get_viewport().gui_get_focus_owner()
			if f != null:
				f.release_focus()
			get_viewport().set_input_as_handled()
		return

	if event is InputEventKey:
		var key_ev: InputEventKey = event as InputEventKey
		if key_ev.pressed and not key_ev.echo:
			if key_ev.keycode == KEY_F3:
				_toggle_telemetry_overlay()
				return
			if (key_ev.keycode == KEY_ENTER or key_ev.keycode == KEY_KP_ENTER) and is_instance_valid(_chat_box) and _chat_box.visible:
				if not (is_instance_valid(_system_menu) and _system_menu.visible):
					_chat_box.focus_chat()
					get_viewport().set_input_as_handled()
					return

	if event.is_action_pressed(&"use_utility_item"):
		_on_use_utility_key_pressed()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"peer_interact"):
		_open_nearest_peer_menu()
	elif event.is_action_pressed(&"toggle_inventory"):
		_toggle_inventory_panel()
	elif event.is_action_pressed(&"toggle_map"):
		_toggle_map_overlay()
	elif event.is_action_pressed(&"toggle_crafting"):
		_toggle_character_sheet_panel()
	elif event.is_action_pressed(&"toggle_talents"):
		_toggle_talent_panel()
	elif event.is_action_pressed(&"toggle_quests"):
		_toggle_quest_log_panel()
	elif event.is_action_pressed(&"ui_cancel"):
		TooltipOverlay.hide_now()
		# Slice 0.28 Esc priority: Targeting -> Peer menu -> Destroy confirm modal -> Open panels -> Active channel -> SystemMenu.
		var cw_esc: ClientWorldController = _session.get_client_world()
		if cw_esc != null and cw_esc.is_item_targeting_active():
			cw_esc.cancel_item_targeting()
			get_viewport().set_input_as_handled()
		elif is_instance_valid(_peer_context_menu) and _peer_context_menu.visible:
			_peer_context_menu.visible = false
		elif is_instance_valid(_destroy_modal) and _destroy_modal.visible:
			_destroy_modal.close_modal()
			get_viewport().set_input_as_handled()
		elif _any_gameplay_panel_open():
			_close_gameplay_panels()
		else:
			if cw_esc != null and cw_esc.is_local_channeling_activity():
				_session.request_cancel_activity()
			else:
				_toggle_system_menu()


func _is_trade_active() -> bool:
	return is_instance_valid(_trade_panel) and _trade_panel.visible


func _close_competing_center_panels(keep_panel: CanvasLayer = null, keep_inventory: bool = false) -> void:
	TooltipOverlay.hide_now()
	for p: CanvasLayer in [_vendor_panel, _bank_panel, _npc_dialogue_panel, _quest_log_panel, _map_overlay, _character_sheet_panel, _talent_panel, _inspect_panel, _peer_context_menu, _system_menu]:
		if is_instance_valid(p) and p != keep_panel and p.visible:
			if p == _vendor_panel:
				_vendor_panel.close_panel()
			elif p == _bank_panel:
				_bank_panel.close_panel()
			elif p == _npc_dialogue_panel:
				_npc_dialogue_panel.close_panel()
			else:
				p.visible = false
	if not keep_inventory and is_instance_valid(_inventory_panel) and _inventory_panel != keep_panel:
		_inventory_panel.set_vendor_sell_mode(false)
		_inventory_panel.visible = false


func _open_nearest_peer_menu() -> void:
	if _is_trade_active():
		if is_instance_valid(_debug_overlay):
			_debug_overlay.show_notice("Finish or cancel your active trade first.", true)
		return
	var cw: ClientWorldController = _session.get_client_world()
	if cw == null or not is_instance_valid(_peer_context_menu):
		return
	var found: Dictionary = cw.find_nearest_interactable_peer(ClientWorldController.PEER_INTERACT_RADIUS)
	if found.is_empty():
		if is_instance_valid(_debug_overlay):
			_debug_overlay.show_notice("No nearby player in range (Press F near a peer or click Party Frames).", false)
		return
	var target_id: int = int(found["peer_id"])
	var target_ghost: bool = bool(found["is_ghost"])
	var screen_pos: Vector2 = found["screen_pos"] as Vector2
	_open_peer_context_menu(target_id, target_ghost, screen_pos)


func _open_peer_context_menu(target_peer_id: int, target_is_ghost: bool, screen_pos: Vector2) -> void:
	if _is_trade_active():
		if is_instance_valid(_debug_overlay):
			_debug_overlay.show_notice("Finish or cancel your active trade first.", true)
		return
	if not is_instance_valid(_peer_context_menu) or target_peer_id <= 0 or target_peer_id == _cached_peer_id:
		return
	var in_my_party: bool = _cached_party_members.has(target_peer_id)
	var i_am_leader: bool = _session.get_local_party_leader_id() == _cached_peer_id and _cached_peer_id > 0
	var cw: ClientWorldController = _session.get_client_world()
	var local_ghost: bool = cw.is_local_ghost() if cw != null else false
	_peer_context_menu.open_for_peer(target_peer_id, screen_pos, in_my_party, i_am_leader, local_ghost, target_is_ghost)


func _any_gameplay_panel_open() -> bool:
	return (
		(is_instance_valid(_vendor_panel) and _vendor_panel.visible)
		or (is_instance_valid(_bank_panel) and _bank_panel.visible)
		or (is_instance_valid(_trade_panel) and _trade_panel.visible)
		or (is_instance_valid(_inspect_panel) and _inspect_panel.visible)
		or (is_instance_valid(_peer_context_menu) and _peer_context_menu.visible)
		or (is_instance_valid(_inventory_panel) and _inventory_panel.visible)
		or (is_instance_valid(_map_overlay) and _map_overlay.visible)
		or (is_instance_valid(_character_sheet_panel) and _character_sheet_panel.visible)
		or (is_instance_valid(_talent_panel) and _talent_panel.visible)
		or (is_instance_valid(_npc_dialogue_panel) and _npc_dialogue_panel.visible)
		or (is_instance_valid(_quest_log_panel) and _quest_log_panel.visible)
		or (is_instance_valid(_destroy_modal) and _destroy_modal.visible)
	)


func _close_gameplay_panels() -> void:
	TooltipOverlay.hide_now()
	if is_instance_valid(_trade_panel) and _trade_panel.visible:
		_session.request_trade_cancel()
		_trade_panel.close_trade_ui()
	if is_instance_valid(_vendor_panel) and _vendor_panel.visible:
		_vendor_panel.close_panel()
	if is_instance_valid(_bank_panel) and _bank_panel.visible:
		_bank_panel.close_panel()
	if is_instance_valid(_inspect_panel):
		_inspect_panel.visible = false
	if is_instance_valid(_peer_context_menu):
		_peer_context_menu.visible = false
	if is_instance_valid(_inventory_panel):
		_inventory_panel.set_vendor_sell_mode(false)
		_inventory_panel.visible = false
	if is_instance_valid(_map_overlay):
		_map_overlay.visible = false
	if is_instance_valid(_character_sheet_panel):
		_character_sheet_panel.visible = false
	if is_instance_valid(_talent_panel):
		_talent_panel.visible = false
	if is_instance_valid(_npc_dialogue_panel):
		_npc_dialogue_panel.close_panel()
	if is_instance_valid(_quest_log_panel):
		_quest_log_panel.visible = false
	if is_instance_valid(_destroy_modal) and _destroy_modal.visible:
		_destroy_modal.close_modal()
	_sync_ui_combat_block()


func _toggle_system_menu() -> void:
	if is_instance_valid(_system_menu):
		var next_open: bool = not _system_menu.visible
		if next_open:
			_close_competing_center_panels(_system_menu, false)
		_system_menu.visible = next_open
		if _system_menu.visible:
			_system_menu.refresh_audio_controls()


func _toggle_telemetry_overlay() -> void:
	if is_instance_valid(_debug_overlay):
		var next_vis: bool = not _debug_overlay.is_telemetry_visible()
		_debug_overlay.set_telemetry_visible(next_vis)
		if is_instance_valid(_system_menu):
			_system_menu.set_telemetry_visible(next_vis)


func _toggle_inventory_panel() -> void:
	if _is_trade_active():
		if is_instance_valid(_debug_overlay):
			_debug_overlay.show_notice("Finish or cancel your active trade first.", true)
		return
	if is_instance_valid(_inventory_panel):
		if _inventory_panel.visible and not _inventory_panel.is_vendor_sell_mode():
			_inventory_panel.visible = false
		else:
			if is_instance_valid(_vendor_panel) and _vendor_panel.visible:
				_vendor_panel.close_panel()
			if is_instance_valid(_system_menu):
				_system_menu.visible = false
			_inventory_panel.open_standalone()


func _toggle_map_overlay() -> void:
	if _is_trade_active():
		if is_instance_valid(_debug_overlay):
			_debug_overlay.show_notice("Finish or cancel your active trade first.", true)
		return
	if is_instance_valid(_map_overlay):
		var next_open: bool = not _map_overlay.visible
		if next_open:
			_close_competing_center_panels(_map_overlay, false)
		_map_overlay.visible = next_open


func _toggle_character_sheet_panel() -> void:
	if _is_trade_active():
		if is_instance_valid(_debug_overlay):
			_debug_overlay.show_notice("Finish or cancel your active trade first.", true)
		return
	if is_instance_valid(_character_sheet_panel):
		var next_open: bool = not _character_sheet_panel.visible
		if next_open:
			# Coexist side-by-side with standalone InventoryPanel [I] (568px left + 546px right <= 1152px).
			_close_competing_center_panels(_character_sheet_panel, true)
			_character_sheet_panel.set_nearby_stations(_session.get_local_nearby_stations())
		_character_sheet_panel.visible = next_open


func _toggle_talent_panel() -> void:
	if _is_trade_active():
		if is_instance_valid(_debug_overlay):
			_debug_overlay.show_notice("Finish or cancel your active trade first.", true)
		return
	if is_instance_valid(_talent_panel):
		var next_open: bool = not _talent_panel.visible
		if next_open:
			_close_competing_center_panels(_talent_panel, false)
		_talent_panel.visible = next_open


func _toggle_quest_log_panel() -> void:
	if _is_trade_active():
		if is_instance_valid(_debug_overlay):
			_debug_overlay.show_notice("Finish or cancel your active trade first.", true)
		return
	if is_instance_valid(_quest_log_panel):
		var next_open: bool = not _quest_log_panel.visible
		if next_open:
			# Confirmation #2: Allow [L] Quest Log (568px left) & standalone [I] (546px right) side-by-side!
			_close_competing_center_panels(_quest_log_panel, true)
		_quest_log_panel.visible = next_open


func _close_all_panels() -> void:
	_close_gameplay_panels()
	if is_instance_valid(_system_menu):
		_system_menu.visible = false
	_sync_ui_combat_block()


func _sync_ui_combat_block() -> void:
	if _is_headless or _session == null:
		return
	var any_open: bool = _any_gameplay_panel_open() or (is_instance_valid(_system_menu) and _system_menu.visible)
	_session.set_ui_skills_blocked(any_open)
	var cw: ClientWorldController = _session.get_client_world()
	if cw != null:
		cw.set_map_open(is_instance_valid(_map_overlay) and _map_overlay.visible)


func _process(delta: float) -> void:
	if not _is_headless and _session != null and _session.is_client_mode:
		_session.set_text_input_focused(_is_text_input_focused())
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
	var race_id: String = ""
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
		elif arg.begins_with("--race="):
			var parsed_race: String = arg.trim_prefix("--race=").to_lower()
			if NetworkSession.RACE_CYCLE.has(parsed_race):
				race_id = parsed_race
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
		"race_id": race_id,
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
	_chat_box.visible = true
	_party_frames.visible = true
	_cached_peer_id = peer_id
	_debug_overlay.set_peer_id(peer_id)
	_combat_hud.set_local_peer_id(peer_id)
	_party_frames.set_local_peer_id(peer_id)
	var effective_race: String = _cli_race_id if not _cli_race_id.is_empty() else "human"
	var effective_class: String = _cli_class_id
	var cli_coercion_warn: String = ""
	if not effective_class.is_empty() and not RaceRegistry.is_class_allowed(effective_race, effective_class):
		var fallback_cls: String = RaceRegistry.get_default_class(effective_race)
		cli_coercion_warn = "CLI warning: %s cannot play %s — switched to %s." % [
			RaceRegistry.get_display_name(effective_race),
			effective_class.capitalize(),
			fallback_cls.capitalize(),
		]
		push_warning(cli_coercion_warn)
		effective_class = fallback_cls

	var bot_suffix: String = " [BOT]" if _cli_bot_enabled else ""
	var race_part: String = RaceRegistry.get_display_name(_cli_race_id) if not _cli_race_id.is_empty() else ""
	var cls_part: String = effective_class.capitalize() if not effective_class.is_empty() else ""
	var id_combo: String = ("%s %s" % [race_part, cls_part]).strip_edges()
	var cls_suffix: String = " (%s)" % id_combo if not id_combo.is_empty() else ""
	DisplayServer.window_set_title("Climb MMO — Client P%d%s%s" % [peer_id, cls_suffix, bot_suffix])

	# Enforce strict startup order: apply --race= BEFORE --class= so class validation sees the target race.
	if not _cli_race_id.is_empty():
		_session.request_set_race(_cli_race_id)
	if not effective_class.is_empty():
		_session.request_set_class(effective_class)
	if not cli_coercion_warn.is_empty():
		if is_instance_valid(_debug_overlay):
			_debug_overlay.show_notice(cli_coercion_warn, true)
		if is_instance_valid(_chat_box):
			_chat_box.append_message("error", 0, cli_coercion_warn)
	if _cli_bot_enabled:
		_session.set_bot_enabled(true)
		_system_menu.set_bot_enabled(true)
		if is_instance_valid(_loot_toast):
			_loot_toast.set_bot_suppressed(true)
		if is_instance_valid(_quest_tracker_hud):
			_quest_tracker_hud.set_bot_suppressed(true)
		if is_instance_valid(_map_overlay):
			_map_overlay.set_bot_mode(true)
		if _audio_manager != null:
			_audio_manager.set_bot_force_muted(true)
	else:
		if is_instance_valid(_loot_toast):
			_loot_toast.set_bot_suppressed(false)
		if is_instance_valid(_quest_tracker_hud):
			_quest_tracker_hud.set_bot_suppressed(false)
		if is_instance_valid(_map_overlay):
			_map_overlay.set_bot_mode(false)
		if _audio_manager != null:
			_audio_manager.set_bot_force_muted(false)
	_inventory_seeded = false
	_known_owned_counts.clear()
	_known_equipped_ids.clear()
	_known_gold = -1
	_talents_seeded = false
	_known_talent_total = 0
	_cached_quests_payload.clear()
	_last_inventory_payload.clear()
	_tracked_quest_ids.clear()
	_known_active_quest_ids.clear()
	_user_cleared_all_quest_pins = false
	_load_quest_pins_from_cfg()
	if is_instance_valid(_combat_hud):
		_session.set_pinned_potion_item_id(_combat_hud.get_pinned_potion_item_id())
	if is_instance_valid(_quest_tracker_hud):
		_quest_tracker_hud.clear_tracker()
	if is_instance_valid(_zone_banner):
		_zone_banner.reset_zone_history()
	if is_instance_valid(_map_overlay):
		_map_overlay.reset_session_state()
	_bind_client_world_signals()
	_system_menu.refresh_audio_controls()
	_sync_dev_status_to_menu()


func _on_client_disconnected(reason: String) -> void:
	if _is_headless:
		return
	_inventory_seeded = false
	_known_owned_counts.clear()
	_known_equipped_ids.clear()
	_known_gold = -1
	_talents_seeded = false
	_known_talent_total = 0
	_cached_quests_payload.clear()
	_last_inventory_payload.clear()
	_tracked_quest_ids.clear()
	_known_active_quest_ids.clear()
	_boss_slain_bound_world = null
	if is_instance_valid(_loot_toast):
		_loot_toast.clear_all()
	if is_instance_valid(_quest_tracker_hud):
		_quest_tracker_hud.clear_tracker()
	if is_instance_valid(_zone_banner):
		_zone_banner.reset_zone_history()
	if is_instance_valid(_map_overlay):
		_map_overlay.reset_session_state()
	_debug_overlay.visible = false
	_combat_hud.visible = false
	_chat_box.visible = false
	_party_frames.visible = false
	_party_frames.hide_banners()
	_close_all_panels()
	if _audio_manager != null:
		_audio_manager.stop_ambience()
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
	var floor_changed: bool = (floor_id != _cached_floor_id)
	_cached_floor_id = floor_id
	_cached_layer_id = layer_id
	_cached_level = level
	if is_instance_valid(_debug_overlay):
		_debug_overlay.set_zone_state(floor_id, layer_id, level)
	if is_instance_valid(_talent_panel):
		_talent_panel.set_in_hub(layer_id == "hub")
	if floor_changed and is_instance_valid(_zone_banner):
		_zone_banner.show_zone_entry(floor_id)
	_bind_client_world_signals()
	_sync_dev_status_to_menu()


func _bind_client_world_signals() -> void:
	if _is_headless or _session == null:
		return
	var cw: ClientWorldController = _session.get_client_world()
	if cw != null and cw != _boss_slain_bound_world:
		_boss_slain_bound_world = cw
		if not cw.boss_slain.is_connected(_on_boss_slain):
			cw.boss_slain.connect(_on_boss_slain)
		if not cw.item_targeting_changed.is_connected(_on_item_targeting_changed):
			cw.item_targeting_changed.connect(_on_item_targeting_changed)
		if not cw.targeted_item_confirmed.is_connected(_on_targeted_item_confirmed):
			cw.targeted_item_confirmed.connect(_on_targeted_item_confirmed)
		if not cw.targeted_item_rejected.is_connected(_on_targeted_item_rejected):
			cw.targeted_item_rejected.connect(_on_targeted_item_rejected)


func _on_boss_slain(boss_name: String) -> void:
	if not _is_headless and is_instance_valid(_zone_banner):
		_zone_banner.show_boss_slain(boss_name)


func _mark_ui_action(action_tag: String) -> void:
	_pending_ui_action = action_tag
	_pending_ui_action_msec = Time.get_ticks_msec()


func _consume_recent_ui_action(max_age_msec: int = 1200) -> String:
	if _pending_ui_action.is_empty():
		return ""
	if Time.get_ticks_msec() - _pending_ui_action_msec > max_age_msec:
		_pending_ui_action = ""
		return ""
	var act: String = _pending_ui_action
	_pending_ui_action = ""
	return act


func _on_ui_equip_requested(instance_uid: int, preferred_slot: String = "") -> void:
	_mark_ui_action("equip")
	_session.request_equip_item(instance_uid, preferred_slot)


func _on_ui_unequip_requested(slot_key: String, target_bag_slot: int = -1) -> void:
	_mark_ui_action("unequip")
	_session.request_unequip_slot(slot_key, target_bag_slot)


func _on_ui_potion_requested(preferred_uid: int = 0) -> void:
	_mark_ui_action("potion")
	_session.request_use_potion(preferred_uid, "")


func _on_potion_item_pinned(item_id: String) -> void:
	_session.set_pinned_potion_item_id(item_id)
	var cfg: ItemConfig = ItemRegistry.get_item(item_id)
	if cfg != null and is_instance_valid(_debug_overlay):
		_debug_overlay.show_notice("Pinned %s to [Q] Potion Slot." % cfg.display_name, false)


func _on_potion_slot_cleared() -> void:
	_session.set_pinned_potion_item_id("")
	if is_instance_valid(_debug_overlay):
		_debug_overlay.show_notice("Unpinned [Q] Potion Slot (Auto-Select active).", false)


func _on_potion_slot_clicked() -> void:
	if _is_trade_active() or (is_instance_valid(_system_menu) and _system_menu.visible):
		return
	_mark_ui_action("potion")
	var pin_id: String = _combat_hud.get_pinned_potion_item_id() if is_instance_valid(_combat_hud) else ""
	_session.request_use_potion(0, pin_id)


func _is_point_inside_any_open_panel(screen_pos: Vector2) -> bool:
	if is_instance_valid(_inventory_panel) and _inventory_panel.visible and _inventory_panel.get_panel_global_rect().has_point(screen_pos):
		return true
	if is_instance_valid(_vendor_panel) and _vendor_panel.visible and _vendor_panel.get_panel_global_rect().has_point(screen_pos):
		return true
	if is_instance_valid(_bank_panel) and _bank_panel.visible and _bank_panel.get_panel_global_rect().has_point(screen_pos):
		return true
	if is_instance_valid(_trade_panel) and _trade_panel.visible and _trade_panel.get_panel_global_rect().has_point(screen_pos):
		return true
	if is_instance_valid(_character_sheet_panel) and _character_sheet_panel.visible and _character_sheet_panel.get_panel_global_rect().has_point(screen_pos):
		return true
	if is_instance_valid(_quest_log_panel) and _quest_log_panel.visible and _quest_log_panel.get_panel_global_rect().has_point(screen_pos):
		return true
	if is_instance_valid(_combat_hud) and _combat_hud.visible and _combat_hud.get_main_panel_global_rect().has_point(screen_pos):
		return true
	return false


func _on_bag_drag_failed_outside(instance_uid: int, item_id: String, quantity: int, mouse_pos: Vector2) -> void:
	# Guardrail #2: Never open Destroy modal if cursor landed anywhere inside an open UI window (safe snap-back!).
	if _is_point_inside_any_open_panel(mouse_pos):
		return
	if _is_trade_active():
		if is_instance_valid(_debug_overlay):
			_debug_overlay.show_notice("Finish or cancel your active trade before destroying items.", true)
		return
	var cfg: ItemConfig = ItemRegistry.get_item(item_id)
	if cfg == null:
		return
	if cfg.is_quest_item:
		if is_instance_valid(_debug_overlay):
			_debug_overlay.show_notice("Quest items cannot be destroyed.", true)
		return
	if is_instance_valid(_destroy_modal):
		_destroy_modal.open_for_item(instance_uid, cfg, quantity)


func _on_confirm_destroy_bag_item(instance_uid: int) -> void:
	if instance_uid > 0:
		_session.request_destroy_bag_item(instance_uid)


func _on_ui_maintenance_kit_requested(instance_uid: int) -> void:
	_mark_ui_action("potion")
	_session.request_use_maintenance_kit(instance_uid)


func _on_ui_cooked_meal_requested(instance_uid: int) -> void:
	_mark_ui_action("potion")
	_session.request_use_cooked_meal(instance_uid)


func _on_ui_triage_requested(instance_uid: int) -> void:
	_mark_ui_action("potion")
	_session.request_use_first_aid_triage(instance_uid)


func _on_ui_learn_scroll_requested(instance_uid: int) -> void:
	_mark_ui_action("quest_accept")
	_session.request_learn_recipe_scroll(instance_uid)


func _find_live_bag_stack_for_item(item_id: String) -> Dictionary:
	var bag_arr: Array = _last_inventory_payload.get("bag", []) as Array
	for item_val: Variant in bag_arr:
		var d: Dictionary = item_val as Dictionary
		var qty_val: int = int(d.get("qty", d.get("quantity", 1)))
		if str(d.get("item_id", "")) == item_id and qty_val > 0:
			return d
	return {}


func _find_bag_entry_by_uid(instance_uid: int) -> Dictionary:
	var bag_arr: Array = _last_inventory_payload.get("bag", []) as Array
	for item_val: Variant in bag_arr:
		var d: Dictionary = item_val as Dictionary
		var uid_val: int = int(d.get("uid", d.get("instance_uid", 0)))
		if uid_val == instance_uid:
			return d
	return {}


func _on_local_utility_cooldowns_updated(gadget_cd: float, triage_cd: float) -> void:
	if not _is_headless and is_instance_valid(_combat_hud):
		_combat_hud.set_utility_cooldowns(gadget_cd, triage_cd)


func _on_ui_pin_utility_item_requested(item_id: String) -> void:
	if _is_headless or not is_instance_valid(_combat_hud):
		return
	if _combat_hud.pin_utility_item(item_id, true):
		_combat_hud.update_inventory_counts(_last_inventory_payload.get("bag", []) as Array)


func _on_utility_item_pinned(item_id: String) -> void:
	# Always sync live bag count immediately (covers both Drag-and-Drop and Shift+R-Click pinning!).
	if is_instance_valid(_combat_hud):
		_combat_hud.update_inventory_counts(_last_inventory_payload.get("bag", []) as Array)
	var cfg: ItemConfig = ItemRegistry.get_item(item_id)
	if cfg != null and is_instance_valid(_debug_overlay):
		_debug_overlay.show_notice("Pinned %s to [G] Utility Slot." % cfg.display_name, false)


func _on_utility_slot_cleared() -> void:
	var cw: ClientWorldController = _session.get_client_world()
	if cw != null and cw.is_item_targeting_active():
		cw.cancel_item_targeting()
	if is_instance_valid(_debug_overlay):
		_debug_overlay.show_notice("Cleared [G] Utility Slot.", false)


func _on_item_targeting_changed(active: bool, _item_id: String) -> void:
	if is_instance_valid(_combat_hud):
		_combat_hud.set_utility_targeting_active(active)


func _on_targeted_item_confirmed(item_id: String, target_pos: Vector2) -> void:
	var stack_dict: Dictionary = _find_live_bag_stack_for_item(item_id)
	var uid: int = int(stack_dict.get("uid", stack_dict.get("instance_uid", 0)))
	if uid <= 0:
		if is_instance_valid(_debug_overlay):
			_debug_overlay.show_notice("Out of %s." % item_id, true)
		return
	_mark_ui_action("craft")
	_session.request_use_gadget_targeted(uid, target_pos)


func _on_targeted_item_rejected(reason: String) -> void:
	if is_instance_valid(_debug_overlay):
		_debug_overlay.show_notice(reason, true)


func _on_use_utility_key_pressed() -> void:
	if _is_trade_active() or (is_instance_valid(_system_menu) and _system_menu.visible):
		return
	# If only the standalone Backpack is open (e.g., right after dragging/pinning), close it cleanly so [G] works right away!
	if _any_gameplay_panel_open():
		var only_inv_open: bool = (
			is_instance_valid(_inventory_panel)
			and _inventory_panel.visible
			and not _inventory_panel.is_vendor_sell_mode()
			and not (is_instance_valid(_vendor_panel) and _vendor_panel.visible)
			and not (is_instance_valid(_bank_panel) and _bank_panel.visible)
			and not (is_instance_valid(_character_sheet_panel) and _character_sheet_panel.visible)
			and not (is_instance_valid(_map_overlay) and _map_overlay.visible)
			and not (is_instance_valid(_talent_panel) and _talent_panel.visible)
			and not (is_instance_valid(_npc_dialogue_panel) and _npc_dialogue_panel.visible)
			and not (is_instance_valid(_quest_log_panel) and _quest_log_panel.visible)
			and not (is_instance_valid(_inspect_panel) and _inspect_panel.visible)
			and not (is_instance_valid(_peer_context_menu) and _peer_context_menu.visible)
		)
		if not only_inv_open:
			return
		_inventory_panel.visible = false
		_sync_ui_combat_block()
	var cw: ClientWorldController = _session.get_client_world()
	if cw != null and cw.is_item_targeting_active():
		# Pressing [G] a second time confirms the throw/placement at the current cursor position.
		cw.confirm_item_targeting_at_cursor()
		return
	_trigger_utility_quickslot(false)


func _on_utility_slot_clicked() -> void:
	var cw: ClientWorldController = _session.get_client_world()
	if cw != null and cw.is_item_targeting_active():
		# Guardrail #1: Clicking the HUD UtilitySlot while already targeting cleanly cancels/toggles Targeting Mode.
		cw.cancel_item_targeting()
		return
	if _is_trade_active() or _any_gameplay_panel_open() or (is_instance_valid(_system_menu) and _system_menu.visible):
		return
	_trigger_utility_quickslot(true)


func _can_enter_world_targeting(cfg: ItemConfig) -> Dictionary:
	var cw: ClientWorldController = _session.get_client_world()
	if cw == null:
		return {"ok": false, "reason": "Not in world."}
	if cw.is_local_ghost():
		return {"ok": false, "reason": "Cannot use %s while a Ghost." % cfg.display_name}
	if _is_trade_active():
		return {"ok": false, "reason": "Finish or cancel your active trade first."}
	# Guardrail #2: Pre-Target Cooldown & Safe-Hub Feedback before opening reticle.
	if is_instance_valid(_combat_hud) and cfg.is_gadget():
		var cd_rem: float = _combat_hud.get_gadget_cooldown_remaining()
		if cd_rem > 0.05:
			return {"ok": false, "reason": "Tinkering Gadget cooldown: %.1fs remaining." % cd_rem}
	if cw.is_local_in_safe_hub():
		return {"ok": false, "reason": "Cannot deploy %s inside a Safe Zone Hub." % cfg.display_name}
	return {"ok": true, "reason": ""}


func _trigger_utility_quickslot(_from_hud_click: bool) -> void:
	if not is_instance_valid(_combat_hud):
		return
	var pinned_id: String = _combat_hud.get_pinned_utility_item_id()
	if pinned_id.is_empty():
		if is_instance_valid(_debug_overlay):
			_debug_overlay.show_notice("No Utility item pinned — Drag or Shift+R-Click a Gadget/Consumable onto [G].", false)
		return
	var cfg: ItemConfig = ItemRegistry.get_item(pinned_id)
	if cfg == null:
		return
	# Guardrail #4: Always resolve a live bag stack by item_id so moving/sorting stacks never breaks [G].
	var stack_dict: Dictionary = _find_live_bag_stack_for_item(pinned_id)
	var live_uid: int = int(stack_dict.get("uid", stack_dict.get("instance_uid", 0)))
	if live_uid <= 0:
		if is_instance_valid(_debug_overlay):
			_debug_overlay.show_notice("Out of %s." % cfg.display_name, true)
		return

	if cfg.uses_world_targeting():
		var chk: Dictionary = _can_enter_world_targeting(cfg)
		if not bool(chk.get("ok", false)):
			if is_instance_valid(_debug_overlay):
				_debug_overlay.show_notice(str(chk.get("reason", "Unavailable.")), true)
			return
		var cw: ClientWorldController = _session.get_client_world()
		if cw != null:
			cw.begin_item_targeting(cfg.item_id, false)
		return

	# Instant-self utility items execute immediately via their existing server handlers.
	if cfg.is_gadget():
		_mark_ui_action("craft")
		_session.request_use_gadget(live_uid)
	elif cfg.is_first_aid_triage():
		_mark_ui_action("potion")
		_session.request_use_first_aid_triage(live_uid)
	elif cfg.is_cooked_meal():
		_mark_ui_action("potion")
		_session.request_use_cooked_meal(live_uid)
	elif cfg.is_maintenance_kit():
		_mark_ui_action("potion")
		_session.request_use_maintenance_kit(live_uid)


func _on_ui_use_gadget_requested(instance_uid: int) -> void:
	var entry: Dictionary = _find_bag_entry_by_uid(instance_uid)
	var iid: String = str(entry.get("item_id", ""))
	var cfg: ItemConfig = ItemRegistry.get_item(iid) if not iid.is_empty() else null
	if cfg != null and cfg.uses_world_targeting():
		# Confirmation #2 + Guardrails #1 & #2: Validate cooldown/Safe Hub first, then close Backpack & enter Targeting Mode with RMB latch!
		var chk: Dictionary = _can_enter_world_targeting(cfg)
		if not bool(chk.get("ok", false)):
			if is_instance_valid(_debug_overlay):
				_debug_overlay.show_notice(str(chk.get("reason", "Unavailable.")), true)
			return
		if is_instance_valid(_inventory_panel):
			_inventory_panel.set_vendor_sell_mode(false)
			_inventory_panel.visible = false
		_sync_ui_combat_block()
		var cw: ClientWorldController = _session.get_client_world()
		if cw != null:
			cw.begin_item_targeting(cfg.item_id, true)
		return
	_mark_ui_action("craft")
	_session.request_use_gadget(instance_uid)


func _on_ui_vendor_buy_requested(item_id: String, target_bag_slot: int = -1) -> void:
	_mark_ui_action("vendor_buy")
	_session.request_vendor_buy(item_id, target_bag_slot)


func _on_ui_vendor_sell_requested(instance_uid: int) -> void:
	_mark_ui_action("vendor_sell")
	_session.request_vendor_sell(instance_uid)


func _on_ui_vendor_repair_requested() -> void:
	_mark_ui_action("vendor_repair")
	_session.request_vendor_repair()


func _on_ui_craft_requested(recipe_id: String) -> void:
	_session.request_craft_recipe(recipe_id)


func _on_ui_bank_deposit_item(instance_uid: int, target_bank_slot: int = -1) -> void:
	_mark_ui_action("bank_deposit")
	_session.request_bank_deposit_item(instance_uid, target_bank_slot)


func _on_ui_bank_withdraw_item(instance_uid: int, target_bag_slot: int = -1) -> void:
	_mark_ui_action("bank_withdraw")
	_session.request_bank_withdraw_item(instance_uid, target_bag_slot)


func _on_local_party_updated(party_id: int, member_ids: Array[int]) -> void:
	if _is_headless:
		return
	_cached_party_id = party_id
	_cached_party_members = member_ids.duplicate()
	if is_instance_valid(_debug_overlay):
		_debug_overlay.set_party_state(party_id, member_ids)
	_sync_dev_status_to_menu()


func _on_local_class_updated(class_id: String) -> void:
	if _is_headless:
		return
	if is_instance_valid(_system_menu):
		_system_menu.set_class_id(class_id)
	if is_instance_valid(_combat_hud):
		_combat_hud.set_class_config(_session.get_class_config(class_id))
	if is_instance_valid(_vendor_panel):
		_vendor_panel.set_viewer_class_id(class_id)
	if is_instance_valid(_bank_panel):
		_bank_panel.set_viewer_class_id(class_id)
	if is_instance_valid(_npc_dialogue_panel):
		_npc_dialogue_panel.set_viewer_class_id(class_id)
	if is_instance_valid(_quest_log_panel):
		_quest_log_panel.set_viewer_class_id(class_id)


func _on_local_race_updated(race_id: String) -> void:
	if _is_headless:
		return
	if is_instance_valid(_system_menu):
		_system_menu.set_race_id(race_id)


func _on_local_combat_snapshot_updated(snap: PlayerSnapshot) -> void:
	if _is_headless:
		return
	if is_instance_valid(_combat_hud):
		_combat_hud.apply_snapshot(snap)
	if is_instance_valid(_inventory_panel):
		_inventory_panel.update_combat_stats(snap, _session.get_class_config(snap.class_id))
	if is_instance_valid(_character_sheet_panel):
		_character_sheet_panel.update_combat_stats(snap, _session.get_class_config(snap.class_id))
		var is_crafting_now: bool = (
			not snap.is_ghost
			and snap.cast_progress > 0.001
			and snap.activity_kind >= PlayerCombatState.ActivityKind.CRAFT_SMITH
		)
		_character_sheet_panel.update_craft_channel(is_crafting_now, snap.cast_progress, snap.channel_label)


func _on_local_boss_snapshot_updated(boss_snap: EnemySnapshot) -> void:
	if not _is_headless and is_instance_valid(_combat_hud):
		_combat_hud.apply_boss_snapshot(boss_snap)


func _on_local_god_mode_updated(enabled: bool) -> void:
	if not _is_headless and is_instance_valid(_system_menu):
		_system_menu.set_god_mode_enabled(enabled)


func _on_bot_toggle_requested() -> void:
	if _session == null:
		return
	var next_state: bool = not _session.is_bot_enabled()
	_session.set_bot_enabled(next_state)
	if is_instance_valid(_system_menu):
		_system_menu.set_bot_enabled(next_state)
	if is_instance_valid(_loot_toast):
		_loot_toast.set_bot_suppressed(next_state)
	if is_instance_valid(_quest_tracker_hud):
		_quest_tracker_hud.set_bot_suppressed(next_state)
		if not next_state and not _cached_quests_payload.is_empty():
			_quest_tracker_hud.update_tracker(_cached_quests_payload, _tracked_quest_ids)
	if is_instance_valid(_debug_overlay):
		_debug_overlay.show_notice("Dev Auto-Pilot: %s" % ("ON" if next_state else "OFF"), false)


func _sync_dev_status_to_menu() -> void:
	if not _is_headless and is_instance_valid(_system_menu):
		_system_menu.set_dev_status(
			_cached_peer_id,
			_cached_floor_id,
			_cached_layer_id,
			_cached_level,
			_cached_party_id,
			_cached_party_members
		)


func _on_local_inventory_updated(payload: Dictionary, repair_cost: int) -> void:
	if _is_headless:
		return
	_last_inventory_payload = payload
	if is_instance_valid(_inventory_panel):
		_inventory_panel.update_inventory(payload)
	if is_instance_valid(_vendor_panel):
		_vendor_panel.update_inventory(payload, repair_cost)
	if is_instance_valid(_character_sheet_panel):
		_character_sheet_panel.update_inventory(payload)
	if is_instance_valid(_trade_panel):
		_trade_panel.update_inventory(payload)
	if is_instance_valid(_bank_panel):
		_bank_panel.update_inventory(payload)
	var bag_arr_t: Array = payload.get("bag", []) as Array
	var cw_inv: ClientWorldController = _session.get_client_world()
	if cw_inv != null:
		cw_inv.set_local_tool_tiers(InventoryService.get_all_tool_tiers_from_payload(bag_arr_t))
		# Cancel active targeting immediately if the player ran out of the currently targeted item.
		if cw_inv.is_item_targeting_active() and _find_live_bag_stack_for_item(cw_inv.get_targeting_item_id()).is_empty():
			cw_inv.cancel_item_targeting()
	_process_inventory_feedback(payload)
	if is_instance_valid(_combat_hud):
		_combat_hud.update_inventory_counts(bag_arr_t)
		var cur_cls: String = _combat_hud.get_active_class_id()
		var eq_dict: Dictionary = payload.get("equipped", {}) as Dictionary
		var bonuses: Dictionary = InventoryService.compute_equipped_payload_bonuses(eq_dict, cur_cls)
		_combat_hud.set_equip_bonus_damage(float(bonuses.get("damage", 0.0)))
		_combat_hud.set_equipped_weapon(
			bonuses.get("weapon_cfg", null) as ItemConfig,
			bonuses.get("offhand_weapon_cfg", null) as ItemConfig
		)


## Guardrail: Diffs combined (bag + equipped) owned totals so unequipping/swapping gear never
## triggers a false Loot Toast, while suppressing initial login/reconnect and Bank withdrawals.
func _process_inventory_feedback(payload: Dictionary) -> void:
	var new_owned: Dictionary = {}
	var new_equipped: Dictionary = {}
	var bag_arr: Array = payload.get("bag", []) as Array
	for item_val: Variant in bag_arr:
		var d: Dictionary = item_val as Dictionary
		var iid: String = str(d.get("item_id", ""))
		var qty: int = maxi(1, int(d.get("qty", d.get("quantity", 1))))
		if not iid.is_empty():
			new_owned[iid] = int(new_owned.get(iid, 0)) + qty
	var eq_dict: Dictionary = payload.get("equipped", {}) as Dictionary
	for slot_key_val: Variant in eq_dict.keys():
		var slot_key: String = str(slot_key_val)
		var d: Dictionary = eq_dict[slot_key] as Dictionary
		var iid: String = str(d.get("item_id", ""))
		if not iid.is_empty():
			new_equipped[slot_key] = iid
			new_owned[iid] = int(new_owned.get(iid, 0)) + 1
	var new_gold: int = int(payload.get("gold", 0))

	if not _inventory_seeded:
		_inventory_seeded = true
		_known_owned_counts = new_owned
		_known_equipped_ids = new_equipped
		_known_gold = new_gold
		return

	var recent_action: String = _consume_recent_ui_action()
	var equip_changed: bool = (new_equipped != _known_equipped_ids)
	var gold_changed: bool = (_known_gold >= 0 and new_gold != _known_gold)
	var bank_open: bool = is_instance_valid(_bank_panel) and _bank_panel.visible
	var suppress_toasts: bool = bank_open or recent_action == "bank_withdraw" or recent_action == "bank_deposit"

	# Detect potion consumption (either via [Q] key or Inventory right-click).
	var prev_pots: int = int(_known_owned_counts.get("health_potion", 0))
	var cur_pots: int = int(new_owned.get("health_potion", 0))
	var used_potion: bool = (
		cur_pots < prev_pots
		and not bank_open
		and not (is_instance_valid(_vendor_panel) and _vendor_panel.visible)
		and not _is_trade_active()
		and recent_action != "vendor_sell"
	)

	# Detect genuinely newly acquired items (strictly total bag + equipped delta > 0).
	var gained_items: Array[Dictionary] = []
	if not suppress_toasts:
		for iid_val: Variant in new_owned.keys():
			var iid: String = str(iid_val)
			var delta_qty: int = int(new_owned[iid]) - int(_known_owned_counts.get(iid, 0))
			if delta_qty > 0:
				var cfg: ItemConfig = ItemRegistry.get_item(iid)
				if cfg != null:
					gained_items.append({"cfg": cfg, "qty": delta_qty})

	_known_owned_counts = new_owned
	_known_equipped_ids = new_equipped
	_known_gold = new_gold

	var played_primary_sfx: bool = false
	if recent_action == "craft" and not gained_items.is_empty():
		if _audio_manager != null:
			_audio_manager.play_ui_sfx("ui_anvil", -1.0)
		played_primary_sfx = true
	elif equip_changed:
		if _audio_manager != null:
			_audio_manager.play_ui_sfx("ui_equip", -1.5)
		played_primary_sfx = true
	elif used_potion or recent_action == "potion":
		if _audio_manager != null:
			_audio_manager.play_ui_sfx("ui_potion", -1.0)
		played_primary_sfx = true
	elif gold_changed and (recent_action == "vendor_buy" or recent_action == "vendor_sell" or recent_action == "vendor_repair" or (is_instance_valid(_vendor_panel) and _vendor_panel.visible)):
		if _audio_manager != null:
			_audio_manager.play_ui_sfx("ui_coin", -1.5)
		played_primary_sfx = true

	if not gained_items.is_empty():
		var src_tag: String = "LOOT RECEIVED"
		if recent_action == "craft":
			src_tag = "ITEM CRAFTED"
		elif recent_action == "vendor_buy":
			src_tag = "PURCHASED"
		elif recent_action == "quest_complete":
			src_tag = "QUEST REWARD"
		var best_rarity: int = -1
		for g: Dictionary in gained_items:
			var gcfg: ItemConfig = g["cfg"] as ItemConfig
			var gqty: int = int(g["qty"])
			if is_instance_valid(_loot_toast):
				_loot_toast.push_loot(gcfg, gqty, src_tag)
			best_rarity = maxi(best_rarity, int(gcfg.rarity))
		if _audio_manager != null:
			if best_rarity >= int(ItemConfig.Rarity.EPIC):
				_audio_manager.play_ui_sfx("ui_loot_epic", 0.0, 0.02)
			elif best_rarity >= int(ItemConfig.Rarity.RARE) and not played_primary_sfx:
				_audio_manager.play_ui_sfx("ui_loot_epic", -2.5, 0.03)
			elif not played_primary_sfx:
				_audio_manager.play_ui_sfx("ui_loot_common", -2.5, 0.05)


func _on_local_professions_updated(payload: Dictionary) -> void:
	if _is_headless:
		return
	if is_instance_valid(_character_sheet_panel):
		_character_sheet_panel.update_professions(payload)
	if is_instance_valid(_inventory_panel):
		_inventory_panel.set_learned_recipes(payload.get("learned_recipes", []) as Array)


func _on_local_talents_updated(payload: Dictionary) -> void:
	if _is_headless:
		return
	var ranks_dict: Dictionary = payload.get("ranks", {}) as Dictionary
	var total_spent: int = 0
	for rv: Variant in ranks_dict.values():
		total_spent += int(rv)
	if _talents_seeded and total_spent > _known_talent_total and _audio_manager != null:
		_audio_manager.play_ui_sfx("ui_talent", -1.5)
	_talents_seeded = true
	_known_talent_total = total_spent
	if is_instance_valid(_talent_panel):
		_talent_panel.update_talents(payload)
	if is_instance_valid(_combat_hud):
		_combat_hud.set_talent_ranks(ranks_dict)
	if is_instance_valid(_character_sheet_panel):
		_character_sheet_panel.update_talents(ranks_dict)


func _on_local_fog_updated(floor_id: String, revealed_chunks: Array) -> void:
	if not _is_headless and is_instance_valid(_map_overlay):
		_map_overlay.add_revealed_chunks(floor_id, revealed_chunks)


func _on_local_all_fog_updated(fog_by_floor: Dictionary) -> void:
	if not _is_headless and is_instance_valid(_map_overlay):
		_map_overlay.set_all_revealed_fog(fog_by_floor)


func _on_local_party_pins_updated(floor_id: String, pins: Array) -> void:
	if not _is_headless and is_instance_valid(_map_overlay):
		_map_overlay.set_party_pins(floor_id, pins)


func _on_local_all_party_pins_updated(pins_by_floor: Dictionary) -> void:
	if not _is_headless and is_instance_valid(_map_overlay):
		_map_overlay.set_all_party_pins(pins_by_floor)


func _on_local_discovered_landmarks_updated(discovered: PackedStringArray) -> void:
	if not _is_headless and is_instance_valid(_map_overlay):
		_map_overlay.set_discovered_landmarks(discovered)


func _on_vendor_opened(vendor_name: String, catalog_ids: Array[String], repair_cost: int) -> void:
	if not _is_headless and is_instance_valid(_vendor_panel):
		_close_competing_center_panels(_vendor_panel, true)
		_vendor_panel.open_vendor(vendor_name, catalog_ids, repair_cost)
		if is_instance_valid(_inventory_panel):
			_inventory_panel.open_vendor_sell_dock()


func _on_vendor_closed() -> void:
	if not _is_headless and is_instance_valid(_vendor_panel):
		_vendor_panel.close_panel()
	if not _is_headless and is_instance_valid(_inventory_panel):
		_inventory_panel.close_vendor_sell_dock()


func _on_crafting_station_opened(profession_id: String, station_id: String) -> void:
	if _is_headless or not is_instance_valid(_character_sheet_panel) or _is_trade_active():
		return
	_close_competing_center_panels(_character_sheet_panel, true)
	_character_sheet_panel.set_nearby_stations(_session.get_local_nearby_stations())
	_character_sheet_panel.open_for_profession(profession_id, station_id)


func _on_local_nearby_stations_updated(station_ids: PackedStringArray) -> void:
	if not _is_headless and is_instance_valid(_character_sheet_panel):
		_character_sheet_panel.set_nearby_stations(station_ids)


func _on_vendor_panel_ui_closed() -> void:
	if not _is_headless and is_instance_valid(_inventory_panel):
		_inventory_panel.close_vendor_sell_dock()


func _on_bank_opened(bank_name: String, bank_payload: Dictionary) -> void:
	if not _is_headless and is_instance_valid(_bank_panel):
		_close_competing_center_panels(_bank_panel, false)
		_bank_panel.open_bank(bank_name, bank_payload)


func _on_bank_updated(bank_payload: Dictionary) -> void:
	if not _is_headless and is_instance_valid(_bank_panel):
		_bank_panel.update_bank(bank_payload)


func _on_bank_closed() -> void:
	if not _is_headless and is_instance_valid(_bank_panel):
		_bank_panel.close_panel()


func _on_ui_accept_quest_requested(quest_id: String, npc_id: String) -> void:
	_mark_ui_action("quest_accept")
	_session.request_accept_quest(quest_id, npc_id)


func _on_ui_complete_quest_requested(quest_id: String, npc_id: String, choice_index: int) -> void:
	_mark_ui_action("quest_complete")
	_session.request_complete_quest(quest_id, npc_id, choice_index)


func _load_quest_pins_from_cfg() -> void:
	if _is_headless or _cli_bot_enabled:
		return
	var cfg: ConfigFile = ConfigFile.new()
	if cfg.load(CombatHud.SETTINGS_PATH) != OK:
		return
	var saved_arr: Variant = cfg.get_value("quests", "pinned_ids", [])
	_user_cleared_all_quest_pins = bool(cfg.get_value("quests", "cleared_all", false))
	_tracked_quest_ids.clear()
	if saved_arr is Array or saved_arr is PackedStringArray:
		for qv: Variant in saved_arr:
			var qid: String = str(qv)
			if not qid.is_empty() and not _tracked_quest_ids.has(qid) and _tracked_quest_ids.size() < QuestTrackerHud.MAX_TRACKED_QUESTS:
				_tracked_quest_ids.append(qid)


func _save_quest_pins_to_cfg() -> void:
	if _is_headless or _cli_bot_enabled:
		return
	var cfg: ConfigFile = ConfigFile.new()
	cfg.load(CombatHud.SETTINGS_PATH)
	cfg.set_value("quests", "pinned_ids", PackedStringArray(_tracked_quest_ids))
	cfg.set_value("quests", "cleared_all", _user_cleared_all_quest_pins)
	cfg.save(CombatHud.SETTINGS_PATH)


func _on_local_quests_updated(payload: Dictionary) -> void:
	if _is_headless:
		return
	_cached_quests_payload = payload
	var active_dict: Dictionary = payload.get("active", {}) as Dictionary
	var pins_changed: bool = false

	# Guardrail #5: Automatically prune completed or abandoned quest_ids from pinned_ids so the 4-quest cap never clogs!
	var i: int = _tracked_quest_ids.size() - 1
	while i >= 0:
		if not active_dict.has(_tracked_quest_ids[i]):
			_tracked_quest_ids.remove_at(i)
			pins_changed = true
		i -= 1

	# Auto-track newly accepted quests (up to MAX_TRACKED_QUESTS).
	for qid_val: Variant in active_dict.keys():
		var qid: String = str(qid_val)
		if not _known_active_quest_ids.has(qid):
			if not _tracked_quest_ids.has(qid) and _tracked_quest_ids.size() < QuestTrackerHud.MAX_TRACKED_QUESTS:
				_tracked_quest_ids.append(qid)
				_user_cleared_all_quest_pins = false
				pins_changed = true

	# Graceful fallback: if no explicit pins remain (e.g. fresh login or all pinned quests completed), auto-display active quests up to 4.
	if _tracked_quest_ids.is_empty() and not _user_cleared_all_quest_pins and not active_dict.is_empty():
		for qid_val: Variant in active_dict.keys():
			if _tracked_quest_ids.size() >= QuestTrackerHud.MAX_TRACKED_QUESTS:
				break
			_tracked_quest_ids.append(str(qid_val))
			pins_changed = true

	if pins_changed:
		_save_quest_pins_to_cfg()

	_known_active_quest_ids.clear()
	for qid_val: Variant in active_dict.keys():
		_known_active_quest_ids[str(qid_val)] = true

	if is_instance_valid(_quest_log_panel):
		_quest_log_panel.update_quests(payload, _tracked_quest_ids)
	if is_instance_valid(_quest_tracker_hud):
		_quest_tracker_hud.update_tracker(payload, _tracked_quest_ids)
	if is_instance_valid(_map_overlay):
		_map_overlay.set_quest_state(payload)


func _on_toggle_track_quest_requested(quest_id: String) -> void:
	if _tracked_quest_ids.has(quest_id):
		_tracked_quest_ids.erase(quest_id)
		_user_cleared_all_quest_pins = _tracked_quest_ids.is_empty()
	else:
		if _tracked_quest_ids.size() >= QuestTrackerHud.MAX_TRACKED_QUESTS:
			_tracked_quest_ids.remove_at(0)
		_tracked_quest_ids.append(quest_id)
		_user_cleared_all_quest_pins = false
	_save_quest_pins_to_cfg()
	if is_instance_valid(_quest_log_panel):
		_quest_log_panel.update_quests(_cached_quests_payload, _tracked_quest_ids)
	if is_instance_valid(_quest_tracker_hud):
		_quest_tracker_hud.update_tracker(_cached_quests_payload, _tracked_quest_ids)


func _on_npc_dialogue_opened(payload: Dictionary) -> void:
	if not _is_headless and is_instance_valid(_npc_dialogue_panel):
		_close_competing_center_panels(_npc_dialogue_panel, false)
		_npc_dialogue_panel.open_dialogue(payload)


func _on_npc_dialogue_closed() -> void:
	if not _is_headless and is_instance_valid(_npc_dialogue_panel):
		_npc_dialogue_panel.close_panel()


func _on_quest_event_received(event_type: String, _quest_title: String, _xp_gained: int, gold_gained: int) -> void:
	if _is_headless or _audio_manager == null:
		return
	if event_type == "accepted" or event_type == "discovery":
		_audio_manager.play_ui_sfx("ui_quest_accept", -1.0, 0.02)
	elif event_type == "completed":
		_audio_manager.play_ui_sfx("ui_quest_complete", -0.5, 0.02)
		if gold_gained > 0:
			_audio_manager.play_ui_sfx("ui_coin", -2.5, 0.04)
	elif event_type == "cache":
		_audio_manager.play_ui_sfx("ui_coin", -1.2, 0.04)


func _on_chat_message_received(channel: String, sender_peer_id: int, text: String) -> void:
	if not _is_headless and is_instance_valid(_chat_box):
		_chat_box.append_message(channel, sender_peer_id, text)


func _on_inspect_result_received(payload: Dictionary) -> void:
	if not _is_headless and is_instance_valid(_inspect_panel):
		_close_competing_center_panels(_inspect_panel, false)
		_inspect_panel.show_inspect(payload)


func _on_party_invite_received(inviter_peer_id: int) -> void:
	if not _is_headless and is_instance_valid(_party_frames):
		_party_frames.show_party_invite(inviter_peer_id)


func _on_party_frames_updated(leader_peer_id: int, members_data: Array) -> void:
	if not _is_headless and is_instance_valid(_party_frames):
		_party_frames.update_party_frames(leader_peer_id, members_data)


func _on_party_member_clicked(peer_id: int, is_ghost: bool, screen_pos: Vector2) -> void:
	_open_peer_context_menu(peer_id, is_ghost, screen_pos)


func _on_trade_request_received(requester_peer_id: int) -> void:
	if not _is_headless and is_instance_valid(_party_frames):
		_party_frames.show_trade_request(requester_peer_id)


func _on_trade_session_updated(payload: Dictionary) -> void:
	if not _is_headless and is_instance_valid(_trade_panel):
		_close_competing_center_panels(_trade_panel, false)
		_trade_panel.update_trade_session(payload)


func _on_trade_closed(reason: String, completed: bool) -> void:
	if _is_headless:
		return
	if is_instance_valid(_trade_panel):
		_trade_panel.close_trade_ui()
	if completed and _audio_manager != null:
		_audio_manager.play_ui_sfx("ui_coin", -1.0)
	if not completed and not reason.is_empty() and is_instance_valid(_debug_overlay):
		_debug_overlay.show_notice(reason, true)


func _on_server_notice_received(message: String, is_error: bool) -> void:
	if _is_headless:
		return
	if is_instance_valid(_debug_overlay):
		_debug_overlay.show_notice(message, is_error)
	if is_instance_valid(_chat_box):
		if is_error:
			_chat_box.append_message("error", 0, message)
		elif message.contains("unavailable, switched to") or message.contains("Moved ") or message.contains("Unequipped "):
			_chat_box.append_message("system", 0, message)


func _on_server_telemetry_updated(summary_text: String) -> void:
	if not _is_headless and is_instance_valid(_server_telemetry_label):
		_server_telemetry_label.text = summary_text

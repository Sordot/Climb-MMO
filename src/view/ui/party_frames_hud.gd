class_name PartyFramesHud
extends CanvasLayer
## Top-left live Party Frames + Party Invite / Trade Request banners (Slice 0.6c).
## Click any party member card to open PeerContextMenu (Inspect / Trade / Kick).

signal member_clicked(peer_id: int, is_ghost: bool, screen_pos: Vector2)
signal leave_party_requested()
signal party_invite_accepted()
signal party_invite_declined()
signal trade_request_accepted()
signal trade_request_declined()

var _local_peer_id: int = 0

@onready var _party_panel: PanelContainer = $Anchor/VBox/PartyPanel
@onready var _party_header: Label = $Anchor/VBox/PartyPanel/PartyVBox/HeaderRow/HeaderLabel
@onready var _leave_btn: Button = $Anchor/VBox/PartyPanel/PartyVBox/HeaderRow/LeaveButton
@onready var _members_box: VBoxContainer = $Anchor/VBox/PartyPanel/PartyVBox/MembersBox

@onready var _invite_banner: PanelContainer = $Anchor/VBox/InviteBanner
@onready var _invite_label: Label = $Anchor/VBox/InviteBanner/VBox/Label
@onready var _invite_accept_btn: Button = $Anchor/VBox/InviteBanner/VBox/Buttons/AcceptButton
@onready var _invite_decline_btn: Button = $Anchor/VBox/InviteBanner/VBox/Buttons/DeclineButton

@onready var _trade_banner: PanelContainer = $Anchor/VBox/TradeBanner
@onready var _trade_label: Label = $Anchor/VBox/TradeBanner/VBox/Label
@onready var _trade_accept_btn: Button = $Anchor/VBox/TradeBanner/VBox/Buttons/AcceptButton
@onready var _trade_decline_btn: Button = $Anchor/VBox/TradeBanner/VBox/Buttons/DeclineButton


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		visible = false
		return
	visible = false
	UiThemeFactory.apply_theme(self)
	if _invite_banner != null:
		_invite_banner.add_theme_stylebox_override(&"panel", UiThemeFactory.make_box(UiThemeFactory.COL_MODAL_BG, UiThemeFactory.COL_EMERALD, 2, 4, 8, 6))
	if _trade_banner != null:
		_trade_banner.add_theme_stylebox_override(&"panel", UiThemeFactory.make_box(UiThemeFactory.COL_MODAL_BG, UiThemeFactory.COL_GOLD, 2, 4, 8, 6))
	_party_panel.visible = false
	_invite_banner.visible = false
	_trade_banner.visible = false

	for btn: Button in [_leave_btn, _invite_accept_btn, _invite_decline_btn, _trade_accept_btn, _trade_decline_btn]:
		btn.focus_mode = Control.FOCUS_NONE

	_leave_btn.pressed.connect(func() -> void:
		_leave_btn.release_focus()
		leave_party_requested.emit()
	)
	_invite_accept_btn.pressed.connect(func() -> void:
		_invite_accept_btn.release_focus()
		_invite_banner.visible = false
		party_invite_accepted.emit()
	)
	_invite_decline_btn.pressed.connect(func() -> void:
		_invite_decline_btn.release_focus()
		_invite_banner.visible = false
		party_invite_declined.emit()
	)
	_trade_accept_btn.pressed.connect(func() -> void:
		_trade_accept_btn.release_focus()
		_trade_banner.visible = false
		trade_request_accepted.emit()
	)
	_trade_decline_btn.pressed.connect(func() -> void:
		_trade_decline_btn.release_focus()
		_trade_banner.visible = false
		trade_request_declined.emit()
	)


func set_local_peer_id(peer_id: int) -> void:
	_local_peer_id = peer_id


func show_party_invite(inviter_peer_id: int) -> void:
	if _invite_label != null:
		_invite_label.text = "P%d invited you to a Party!" % inviter_peer_id
	if _invite_banner != null:
		_invite_banner.visible = true


func show_trade_request(requester_peer_id: int) -> void:
	if _trade_label != null:
		_trade_label.text = "P%d wants to Trade!" % requester_peer_id
	if _trade_banner != null:
		_trade_banner.visible = true


func hide_banners() -> void:
	if _invite_banner != null:
		_invite_banner.visible = false
	if _trade_banner != null:
		_trade_banner.visible = false


func update_party_frames(leader_peer_id: int, members_data: Array) -> void:
	if _party_panel == null or _members_box == null:
		return
	if members_data.size() <= 1:
		_party_panel.visible = false
		for child: Node in _members_box.get_children():
			child.queue_free()
		return

	_party_panel.visible = true
	_party_header.text = "Party (%d/%d)" % [members_data.size(), PartyService.MAX_PARTY_SIZE]

	for child: Node in _members_box.get_children():
		child.queue_free()

	for m_val: Variant in members_data:
		var m: Dictionary = m_val as Dictionary
		var mid: int = int(m.get("peer_id", 0))
		var cls_name: String = str(m.get("class_name", "Adv"))
		var lv: int = int(m.get("level", 1))
		var hp: float = float(m.get("hp", 100.0))
		var max_hp: float = maxf(1.0, float(m.get("max_hp", 100.0)))
		var shield_hp: float = float(m.get("shield_hp", 0.0))
		var mana: float = float(m.get("mana", 0.0))
		var max_mana: float = maxf(1.0, float(m.get("max_mana", 100.0)))
		var uses_mana: bool = bool(m.get("uses_mana", false))
		var is_ghost: bool = bool(m.get("is_ghost", false))
		var statuses: Array = m.get("statuses", []) as Array

		var card: PanelContainer = PanelContainer.new()
		card.custom_minimum_size = Vector2(204.0, 0.0)
		UiThemeFactory.style_section_card(card, UiThemeFactory.COL_GOLD if mid == leader_peer_id else UiThemeFactory.COL_ROW_BORDER, 1)
		var vb: VBoxContainer = VBoxContainer.new()
		vb.add_theme_constant_override(&"separation", 2)
		card.add_child(vb)

		var top_row: HBoxContainer = HBoxContainer.new()
		var leader_tag: String = "[L] " if mid == leader_peer_id else ""
		var self_tag: String = " (You)" if mid == _local_peer_id else ""
		var ghost_tag: String = " [GHOST]" if is_ghost else ""
		var name_btn: Button = Button.new()
		name_btn.flat = true
		name_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		name_btn.focus_mode = Control.FOCUS_NONE
		name_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_btn.add_theme_font_size_override(&"font_size", 11)
		name_btn.text = "%sP%d%s — Lv%d %s%s" % [leader_tag, mid, self_tag, lv, cls_name, ghost_tag]
		name_btn.modulate = Color(0.58, 0.94, 1.0, 1.0) if is_ghost else (Color(0.98, 0.88, 0.45, 1.0) if mid == leader_peer_id else Color.WHITE)
		if mid != _local_peer_id:
			var cap_id: int = mid
			var cap_ghost: bool = is_ghost
			name_btn.pressed.connect(func() -> void:
				name_btn.release_focus()
				member_clicked.emit(cap_id, cap_ghost, get_viewport().get_mouse_position())
			)
		else:
			name_btn.disabled = true
		top_row.add_child(name_btn)
		vb.add_child(top_row)

		# HP Bar + Spirit Barrier overlay
		var hp_bar: ProgressBar = ProgressBar.new()
		hp_bar.custom_minimum_size = Vector2(0.0, 12.0)
		hp_bar.max_value = max_hp
		hp_bar.value = clampf(hp, 0.0, max_hp)
		hp_bar.show_percentage = false
		hp_bar.modulate = Color.WHITE
		var hp_fill_col: Color = Color(0.42, 0.68, 0.82, 0.85) if is_ghost else Color(0.84, 0.22, 0.26, 1.0)
		hp_bar.add_theme_stylebox_override(&"fill", UiThemeFactory.make_box(hp_fill_col, Color(1.0, 1.0, 1.0, 0.18), 0, 3, 0, 0))
		hp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if shield_hp > 0.5:
			var srect: ColorRect = ColorRect.new()
			srect.color = Color(0.42, 0.94, 1.0, 0.65)
			srect.mouse_filter = Control.MOUSE_FILTER_IGNORE
			srect.size = Vector2(196.0 * clampf(shield_hp / max_hp, 0.0, 1.0), 12.0)
			hp_bar.add_child(srect)
		var hp_lbl: Label = Label.new()
		hp_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
		hp_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hp_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		hp_lbl.add_theme_font_size_override(&"font_size", 9)
		hp_lbl.add_theme_color_override(&"font_color", Color.WHITE)
		UiThemeFactory.apply_hud_outline(hp_lbl, 2)
		var sh_str: String = " (+%d)" % int(roundf(shield_hp)) if shield_hp >= 1.0 else ""
		hp_lbl.text = "%d/%d%s" % [int(roundf(hp)), int(roundf(max_hp)), sh_str]
		hp_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hp_bar.add_child(hp_lbl)
		vb.add_child(hp_bar)

		if uses_mana:
			var mp_bar: ProgressBar = ProgressBar.new()
			mp_bar.custom_minimum_size = Vector2(0.0, 8.0)
			mp_bar.max_value = max_mana
			mp_bar.value = clampf(mana, 0.0, max_mana)
			mp_bar.show_percentage = false
			mp_bar.modulate = Color.WHITE
			mp_bar.add_theme_stylebox_override(&"fill", UiThemeFactory.make_box(Color(0.24, 0.54, 0.96, 1.0), Color(1.0, 1.0, 1.0, 0.15), 0, 3, 0, 0))
			mp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
			vb.add_child(mp_bar)

		if not statuses.is_empty():
			var st_row: HBoxContainer = HBoxContainer.new()
			st_row.add_theme_constant_override(&"separation", 4)
			for s_val: Variant in statuses:
				var sarr: Array = s_val as Array
				if sarr.size() < 4:
					continue
				var eid: String = str(sarr[0])
				var rem: float = float(sarr[1])
				var scfg: StatusEffectConfig = StatusEffectRegistry.get_effect(eid)
				var slbl: Label = Label.new()
				slbl.add_theme_font_size_override(&"font_size", 9)
				slbl.text = "[%s %.0fs]" % [scfg.badge_code if scfg != null else eid.left(3).to_upper(), maxf(0.0, rem)]
				slbl.modulate = scfg.badge_color if scfg != null else Color.WHITE
				st_row.add_child(slbl)
			vb.add_child(st_row)

		_members_box.add_child(card)

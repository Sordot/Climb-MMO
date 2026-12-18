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

class MemberCardWidget extends RefCounted:
	var peer_id: int = 0
	var is_ghost: bool = false
	var is_leader: bool = false
	var root: PanelContainer = null
	var crest_rect: TextureRect = null
	var name_btn: Button = null
	var hp_bar: ProgressBar = null
	var shield_rect: ColorRect = null
	var hp_lbl: Label = null
	var mp_bar: ProgressBar = null
	var status_lbl: RichTextLabel = null
	var last_class_key: String = ""
	var last_name_text: String = ""
	var last_hp_text: String = ""
	var last_status_bb: String = ""
	var last_ghost_style: int = -1
	var last_leader_style: int = -1


var _local_peer_id: int = 0
## peer_id -> MemberCardWidget (reused across updates; zero 3 Hz tree rebuilds)
var _member_cards: Dictionary = {}
var _last_header_count: int = -1
var _sb_card_leader: StyleBoxFlat = null
var _sb_card_normal: StyleBoxFlat = null
var _sb_hp_alive: StyleBoxFlat = null
var _sb_hp_ghost: StyleBoxFlat = null
var _sb_mp_fill: StyleBoxFlat = null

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
	_sb_card_leader = UiThemeFactory.make_box(UiThemeFactory.COL_SECTION_BG, UiThemeFactory.COL_GOLD, 1, 4, 8, 6)
	_sb_card_normal = UiThemeFactory.make_box(UiThemeFactory.COL_SECTION_BG, UiThemeFactory.COL_ROW_BORDER, 1, 4, 8, 6)
	_sb_hp_alive = UiThemeFactory.make_box(Color(0.84, 0.22, 0.26, 1.0), Color(1.0, 1.0, 1.0, 0.18), 0, 3, 0, 0)
	_sb_hp_ghost = UiThemeFactory.make_box(Color(0.42, 0.68, 0.82, 0.85), Color(1.0, 1.0, 1.0, 0.18), 0, 3, 0, 0)
	_sb_mp_fill = UiThemeFactory.make_box(Color(0.24, 0.54, 0.96, 1.0), Color(1.0, 1.0, 1.0, 0.15), 0, 3, 0, 0)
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
		if _party_panel.visible:
			_party_panel.visible = false
		if not _member_cards.is_empty():
			for card_val: Variant in _member_cards.values():
				var cw: MemberCardWidget = card_val as MemberCardWidget
				if is_instance_valid(cw.root):
					cw.root.queue_free()
			_member_cards.clear()
		_last_header_count = -1
		return

	if not _party_panel.visible:
		_party_panel.visible = true
	if _last_header_count != members_data.size():
		_last_header_count = members_data.size()
		_party_header.text = "Party (%d/%d)" % [members_data.size(), PartyService.MAX_PARTY_SIZE]

	var seen_ids: Dictionary = {}
	for m_val: Variant in members_data:
		var m: Dictionary = m_val as Dictionary
		var mid: int = int(m.get("peer_id", 0))
		if mid <= 0:
			continue
		seen_ids[mid] = true
		var card: MemberCardWidget = _member_cards.get(mid, null) as MemberCardWidget
		if card == null or not is_instance_valid(card.root):
			card = _create_member_card(mid)
			_member_cards[mid] = card
			_members_box.add_child(card.root)
		_update_member_card(card, m, leader_peer_id)

	var to_remove: Array[int] = []
	for pid_val: Variant in _member_cards.keys():
		var pid: int = int(pid_val)
		if not seen_ids.has(pid):
			to_remove.append(pid)
	for pid: int in to_remove:
		var old_card: MemberCardWidget = _member_cards[pid] as MemberCardWidget
		_member_cards.erase(pid)
		if old_card != null and is_instance_valid(old_card.root):
			old_card.root.queue_free()


func _create_member_card(mid: int) -> MemberCardWidget:
	var w: MemberCardWidget = MemberCardWidget.new()
	w.peer_id = mid

	var card: PanelContainer = PanelContainer.new()
	card.custom_minimum_size = Vector2(204.0, 0.0)
	card.add_theme_stylebox_override(&"panel", _sb_card_normal)
	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override(&"separation", 2)
	card.add_child(vb)

	var hdr_row: HBoxContainer = HBoxContainer.new()
	hdr_row.add_theme_constant_override(&"separation", 4)
	vb.add_child(hdr_row)

	var crest: TextureRect = TextureRect.new()
	crest.custom_minimum_size = Vector2(16.0, 16.0)
	crest.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	crest.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	crest.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	crest.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	crest.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hdr_row.add_child(crest)

	var name_btn: Button = Button.new()
	name_btn.flat = true
	name_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	name_btn.focus_mode = Control.FOCUS_NONE
	name_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_btn.add_theme_font_size_override(&"font_size", 11)
	if mid != _local_peer_id:
		name_btn.pressed.connect(func() -> void:
			name_btn.release_focus()
			member_clicked.emit(w.peer_id, w.is_ghost, get_viewport().get_mouse_position())
		)
	else:
		name_btn.disabled = true
	hdr_row.add_child(name_btn)

	var hp_bar: ProgressBar = ProgressBar.new()
	hp_bar.custom_minimum_size = Vector2(0.0, 12.0)
	hp_bar.show_percentage = false
	hp_bar.modulate = Color.WHITE
	hp_bar.add_theme_stylebox_override(&"fill", _sb_hp_alive)
	hp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var srect: ColorRect = ColorRect.new()
	srect.color = Color(0.42, 0.94, 1.0, 0.65)
	srect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	srect.visible = false
	hp_bar.add_child(srect)

	var hp_lbl: Label = Label.new()
	hp_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	hp_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hp_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hp_lbl.add_theme_font_size_override(&"font_size", 9)
	hp_lbl.add_theme_color_override(&"font_color", Color.WHITE)
	UiThemeFactory.apply_hud_outline(hp_lbl, 2)
	hp_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_bar.add_child(hp_lbl)
	vb.add_child(hp_bar)

	var mp_bar: ProgressBar = ProgressBar.new()
	mp_bar.custom_minimum_size = Vector2(0.0, 8.0)
	mp_bar.show_percentage = false
	mp_bar.modulate = Color.WHITE
	mp_bar.add_theme_stylebox_override(&"fill", _sb_mp_fill)
	mp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mp_bar.visible = false
	vb.add_child(mp_bar)

	var status_lbl: RichTextLabel = RichTextLabel.new()
	status_lbl.bbcode_enabled = true
	status_lbl.fit_content = true
	status_lbl.scroll_active = false
	status_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_lbl.add_theme_font_size_override(&"normal_font_size", 9)
	status_lbl.visible = false
	vb.add_child(status_lbl)

	w.root = card
	w.crest_rect = crest
	w.name_btn = name_btn
	w.hp_bar = hp_bar
	w.shield_rect = srect
	w.hp_lbl = hp_lbl
	w.mp_bar = mp_bar
	w.status_lbl = status_lbl
	return w


func _update_member_card(w: MemberCardWidget, m: Dictionary, leader_peer_id: int) -> void:
	var mid: int = w.peer_id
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

	w.is_ghost = is_ghost
	w.is_leader = (mid == leader_peer_id)

	var leader_int: int = 1 if w.is_leader else 0
	if w.last_leader_style != leader_int:
		w.last_leader_style = leader_int
		w.root.add_theme_stylebox_override(&"panel", _sb_card_leader if w.is_leader else _sb_card_normal)

	var cls_key: String = cls_name.to_lower()
	if cls_key != w.last_class_key and w.crest_rect != null:
		w.last_class_key = cls_key
		w.crest_rect.texture = UiThemeFactory.get_class_crest(cls_key)
		w.crest_rect.visible = w.crest_rect.texture != null

	var leader_tag: String = "[L] " if w.is_leader else ""
	var self_tag: String = " (You)" if mid == _local_peer_id else ""
	var ghost_tag: String = " [GHOST]" if is_ghost else ""
	var next_name: String = "%sP%d%s — Lv%d %s%s" % [leader_tag, mid, self_tag, lv, cls_name, ghost_tag]
	if next_name != w.last_name_text:
		w.last_name_text = next_name
		w.name_btn.text = next_name
		w.name_btn.modulate = Color(0.58, 0.94, 1.0, 1.0) if is_ghost else (Color(0.98, 0.88, 0.45, 1.0) if w.is_leader else Color.WHITE)

	var ghost_int: int = 1 if is_ghost else 0
	if w.last_ghost_style != ghost_int:
		w.last_ghost_style = ghost_int
		w.hp_bar.add_theme_stylebox_override(&"fill", _sb_hp_ghost if is_ghost else _sb_hp_alive)

	var sh_str: String = " (+%d)" % int(roundf(shield_hp)) if shield_hp >= 1.0 else ""
	var next_hp: String = "%d/%d%s" % [int(roundf(hp)), int(roundf(max_hp)), sh_str]
	if next_hp != w.last_hp_text:
		w.last_hp_text = next_hp
		w.hp_bar.max_value = max_hp
		w.hp_bar.value = clampf(hp, 0.0, max_hp)
		w.hp_lbl.text = next_hp
		if shield_hp > 0.5:
			w.shield_rect.visible = true
			w.shield_rect.size = Vector2(196.0 * clampf(shield_hp / max_hp, 0.0, 1.0), 12.0)
		else:
			w.shield_rect.visible = false

	if w.mp_bar.visible != uses_mana:
		w.mp_bar.visible = uses_mana
	if uses_mana:
		w.mp_bar.max_value = max_mana
		w.mp_bar.value = clampf(mana, 0.0, max_mana)

	var bb_parts: PackedStringArray = PackedStringArray()
	for s_val: Variant in statuses:
		var sarr: Array = s_val as Array
		if sarr.size() < 4:
			continue
		var eid: String = str(sarr[0])
		var rem: float = float(sarr[1])
		var scfg: StatusEffectConfig = StatusEffectRegistry.get_effect(eid)
		var code: String = scfg.badge_code if scfg != null else eid.left(3).to_upper()
		var hex: String = "#" + (scfg.badge_color if scfg != null else Color.WHITE).to_html(false)
		bb_parts.append("[color=%s][%s %.0fs][/color]" % [hex, code, maxf(0.0, rem)])
	var next_bb: String = " ".join(bb_parts)
	if next_bb != w.last_status_bb:
		w.last_status_bb = next_bb
		w.status_lbl.visible = not next_bb.is_empty()
		if not next_bb.is_empty():
			w.status_lbl.text = next_bb

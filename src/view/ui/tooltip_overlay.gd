class_name TooltipOverlay
extends CanvasLayer
## Unified client-only hover tooltip overlay (Slice 0.6e rich typography overhaul).
## Features bold FontVariation headings, optional 24x24 pixel-art icon preview, scannable key-stat
## pill strip, BBCode RichTextLabel body, clean footer, screen-edge clamping, and zero flicker.

static var _instance: TooltipOverlay = null

const CURSOR_OFFSET: Vector2 = Vector2(15.0, 15.0)
const SCREEN_MARGIN: float = 10.0
const TOOLTIP_WIDTH: float = 286.0

const HEX_GOLD: String = "#f6d458"
const HEX_GREEN: String = "#5ce690"
const HEX_CYAN: String = "#5ce2ff"
const HEX_AMBER: String = "#f8b442"
const HEX_RED: String = "#ff6868"
const HEX_VIOLET: String = "#c888ff"
const HEX_MUTED: String = "#a8b4c8"

@onready var _panel: PanelContainer = $TooltipPanel
@onready var _icon_frame: PanelContainer = $TooltipPanel/VBox/HeaderRow/IconFrame
@onready var _icon_rect: TextureRect = $TooltipPanel/VBox/HeaderRow/IconFrame/IconRect
@onready var _title_label: Label = $TooltipPanel/VBox/HeaderRow/HeaderVBox/TitleLabel
@onready var _sub_label: Label = $TooltipPanel/VBox/HeaderRow/HeaderVBox/SubtitleLabel
@onready var _stat_strip: HFlowContainer = $TooltipPanel/VBox/StatStrip
@onready var _sep_top: HSeparator = $TooltipPanel/VBox/SepTop
@onready var _body_text: RichTextLabel = $TooltipPanel/VBox/BodyText
@onready var _sep_bottom: HSeparator = $TooltipPanel/VBox/SepBottom
@onready var _footer_label: Label = $TooltipPanel/VBox/FooterLabel


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		visible = false
		set_process(false)
		return
	_instance = self
	visible = true
	UiThemeFactory.apply_theme(self)
	if _title_label != null:
		UiThemeFactory.apply_bold_font(_title_label, 15)
	if _icon_frame != null:
		_icon_frame.add_theme_stylebox_override(&"panel", UiThemeFactory.make_box(Color(0.08, 0.10, 0.15, 0.96), Color(0.38, 0.46, 0.62, 0.90), 1, 4, 2, 2))
	if _icon_rect != null:
		_icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if _body_text != null:
		_body_text.fit_content = true
		_body_text.scroll_active = false
		_body_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_body_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _panel != null:
		_panel.visible = false
		_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_apply_border_accent(Color(0.56, 0.66, 0.82, 0.95))


func _exit_tree() -> void:
	if _instance == self:
		_instance = null


var _last_mouse_pos: Vector2 = Vector2(-9999.0, -9999.0)
var _size_dirty: bool = true


func _process(_delta: float) -> void:
	if _panel != null and _panel.visible:
		_reposition_to_mouse(false)


func _apply_border_accent(accent: Color) -> void:
	if _panel == null:
		return
	var sb: StyleBoxFlat = UiThemeFactory.make_box(
		Color(0.045, 0.055, 0.085, 0.97),
		Color(accent.r, accent.g, accent.b, 0.92),
		2, 5, 12, 10
	)
	_panel.add_theme_stylebox_override(&"panel", sb)


func _reposition_to_mouse(force_resize: bool = false) -> void:
	var vp: Viewport = get_viewport()
	if vp == null or _panel == null or not _panel.visible:
		return
	var mouse_pos: Vector2 = vp.get_mouse_position()
	var need_resize: bool = force_resize or _size_dirty
	if not need_resize and mouse_pos.distance_squared_to(_last_mouse_pos) < 0.25:
		return
	_last_mouse_pos = mouse_pos
	if need_resize:
		_size_dirty = false
		_panel.custom_minimum_size = Vector2(TOOLTIP_WIDTH, 0.0)
		_panel.size = Vector2(TOOLTIP_WIDTH, 0.0)
		_panel.reset_size()
	var vp_size: Vector2 = vp.get_visible_rect().size
	var psize: Vector2 = _panel.size
	var target: Vector2 = mouse_pos + CURSOR_OFFSET
	if target.x + psize.x + SCREEN_MARGIN > vp_size.x:
		target.x = mouse_pos.x - psize.x - 12.0
	if target.y + psize.y + SCREEN_MARGIN > vp_size.y:
		target.y = mouse_pos.y - psize.y - 12.0
	target.x = clampf(target.x, SCREEN_MARGIN, maxf(SCREEN_MARGIN, vp_size.x - psize.x - SCREEN_MARGIN))
	target.y = clampf(target.y, SCREEN_MARGIN, maxf(SCREEN_MARGIN, vp_size.y - psize.y - SCREEN_MARGIN))
	_panel.position = target


static func hide_now() -> void:
	if is_instance_valid(_instance) and _instance._panel != null:
		_instance._panel.visible = false


static func show_rich(
	title: String,
	title_color: Color,
	subtitle: String,
	stat_pills: Array[Dictionary],
	bbcode_lines: Array[String],
	footer: String = "",
	footer_color: Color = Color(0.80, 0.84, 0.92, 1.0),
	border_accent: Color = Color(0.56, 0.66, 0.82, 0.95),
	icon_tex: Texture2D = null
) -> void:
	if not is_instance_valid(_instance) or _instance._panel == null:
		return

	_instance._apply_border_accent(border_accent)

	if _instance._icon_frame != null and _instance._icon_rect != null:
		_instance._icon_frame.visible = icon_tex != null
		_instance._icon_rect.texture = icon_tex

	_instance._title_label.text = title
	_instance._title_label.add_theme_color_override(&"font_color", title_color)
	_instance._sub_label.text = subtitle
	_instance._sub_label.visible = not subtitle.is_empty()

	for child: Node in _instance._stat_strip.get_children():
		child.queue_free()
	for pill_def: Dictionary in stat_pills:
		var p_txt: String = str(pill_def.get("text", ""))
		var p_col: Color = pill_def.get("color", UiThemeFactory.COL_GOLD) as Color
		if not p_txt.is_empty():
			_instance._stat_strip.add_child(UiThemeFactory.create_stat_pill(p_txt, p_col))
	_instance._stat_strip.visible = not stat_pills.is_empty()

	var has_body: bool = not bbcode_lines.is_empty()
	_instance._body_text.text = "\n".join(bbcode_lines)
	_instance._body_text.visible = has_body
	_instance._sep_top.visible = has_body

	var has_footer: bool = not footer.is_empty()
	_instance._footer_label.text = footer
	_instance._footer_label.modulate = footer_color
	_instance._footer_label.visible = has_footer
	_instance._sep_bottom.visible = has_footer

	_instance._panel.visible = true
	_instance._size_dirty = true
	_instance._reposition_to_mouse(true)
	_instance.call_deferred(&"_reposition_to_mouse", true)


static func show_item(cfg: ItemConfig, inst: ItemInstance = null, action_hint: String = "", viewer_class_id: String = "") -> void:
	if cfg == null:
		hide_now()
		return
	var rarity_names: Array[String] = ["Common", "Uncommon", "Rare", "Epic"]
	var r_idx: int = clampi(int(cfg.rarity), 0, rarity_names.size() - 1)
	var type_names: Array[String] = ["Weapon", "Armor", "Consumable", "Material", "Recipe Scroll"]
	var t_idx: int = clampi(int(cfg.item_type), 0, type_names.size() - 1)

	var category_part: String = type_names[t_idx]
	if cfg.is_bag_pack():
		category_part = "Backpack Pack"
	elif cfg.is_maintenance_kit():
		category_part = "Maintenance Kit"
	elif cfg.is_cooked_meal():
		category_part = "Cooked Meal (OOC)"
	elif cfg.is_first_aid_triage():
		category_part = "First Aid Triage"
	elif cfg.is_gadget():
		category_part = "Tinkering Gadget"
	elif cfg.is_recipe_scroll():
		category_part = "Recipe Scroll"
	elif cfg.is_gathering_tool():
		category_part = "Passive %s Tool" % ProfessionService.get_profession_display_name(cfg.tool_profession_id)
	elif cfg.is_equippable():
		var w_lbl: String = ItemConfig.get_weapon_type_label(cfg.weapon_type)
		var a_lbl: String = ItemConfig.get_armor_weight_label(cfg.armor_weight)
		if not w_lbl.is_empty():
			category_part = w_lbl
		elif not a_lbl.is_empty():
			category_part = "%s %s" % [a_lbl, cfg.get_slot_key().capitalize()]
		else:
			category_part = "%s  ·  %s" % [type_names[t_idx], cfg.get_slot_key().capitalize()]
	var sub: String = "%s  ·  %s" % [rarity_names[r_idx], category_part]

	var pills: Array[Dictionary] = []
	if cfg.equip_slot == ItemConfig.EquipSlot.WEAPON and cfg.weapon_type != ItemConfig.WeaponType.NONE:
		var prof: Dictionary = cfg.get_effective_attack_profile()
		pills.append({"text": "Speed %.2fs" % float(prof["interval"]), "color": UiThemeFactory.COL_AMBER})
		pills.append({"text": "%.2fx" % float(prof["damage_mult"]), "color": Color(0.95, 0.84, 0.52, 1.0)})
		if bool(prof["is_ranged"]):
			pills.append({"text": "Ranged (0 MP)", "color": Color(0.42, 0.90, 1.0, 1.0)})
		if cfg.is_two_handed_weapon():
			pills.append({"text": "2H", "color": Color(0.96, 0.62, 0.36, 1.0)})
		elif cfg.weapon_type == ItemConfig.WeaponType.DAGGER:
			pills.append({"text": "Dual-Wield", "color": Color(0.76, 0.62, 1.0, 1.0)})
	if cfg.is_bag_pack():
		pills.append({"text": "+%d Bag Slots" % cfg.bag_bonus_slots, "color": UiThemeFactory.COL_GOLD})
		pills.append({"text": "%d Total" % (CharacterRecord.DEFAULT_BAG_CAPACITY + cfg.bag_bonus_slots), "color": UiThemeFactory.COL_EMERALD})
	if cfg.is_maintenance_kit():
		var kit_se: StatusEffectConfig = StatusEffectRegistry.get_effect(cfg.applies_status_effect_id)
		if kit_se != null:
			if kit_se.bonus_melee_damage > 0.0:
				pills.append({"text": "+%d Melee DMG" % int(kit_se.bonus_melee_damage), "color": UiThemeFactory.COL_GOLD})
			if kit_se.bonus_ranged_damage > 0.0:
				pills.append({"text": "+%d Ranged/Staff DMG" % int(kit_se.bonus_ranged_damage), "color": UiThemeFactory.COL_AMBER})
			if kit_se.bonus_spell_heal_power > 0.0:
				pills.append({"text": "+%d Spell/Heal" % int(kit_se.bonus_spell_heal_power), "color": UiThemeFactory.COL_BOP})
			if kit_se.bonus_defense > 0.0:
				pills.append({"text": "+%d DEF" % int(kit_se.bonus_defense), "color": Color(0.45, 0.85, 1.0, 1.0)})
			if kit_se.bonus_max_hp > 0.0:
				pills.append({"text": "+%d Max HP" % int(kit_se.bonus_max_hp), "color": UiThemeFactory.COL_EMERALD})
			if kit_se.bonus_max_mana > 0.0:
				pills.append({"text": "+%d Max MP" % int(kit_se.bonus_max_mana), "color": Color(0.42, 0.86, 1.0, 1.0)})
			pills.append({"text": "%dm Buff" % int(roundf(kit_se.duration_sec / 60.0)), "color": Color(0.74, 0.86, 1.0, 1.0)})
	if cfg.is_cooked_meal():
		var wf_se: StatusEffectConfig = StatusEffectRegistry.get_effect(cfg.applies_status_effect_id)
		if cfg.heal_amount > 0.0:
			pills.append({"text": "+%d HP (OOC)" % int(cfg.heal_amount), "color": UiThemeFactory.COL_EMERALD})
		if wf_se != null:
			if wf_se.bonus_max_hp > 0.0:
				pills.append({"text": "+%d Max HP" % int(wf_se.bonus_max_hp), "color": UiThemeFactory.COL_EMERALD})
			if wf_se.bonus_max_mana > 0.0:
				pills.append({"text": "+%d Max MP" % int(wf_se.bonus_max_mana), "color": Color(0.42, 0.86, 1.0, 1.0)})
			if wf_se.bonus_all_damage > 0.0:
				pills.append({"text": "+%d DMG/Spell" % int(wf_se.bonus_all_damage), "color": UiThemeFactory.COL_GOLD})
			if wf_se.bonus_ooc_hp_regen > 0.0:
				pills.append({"text": "+%.1f OOC HP/s" % wf_se.bonus_ooc_hp_regen, "color": Color(0.54, 0.98, 0.72, 1.0)})
			pills.append({"text": "%dm Well-Fed" % int(roundf(wf_se.duration_sec / 60.0)), "color": UiThemeFactory.COL_AMBER})
	if cfg.is_first_aid_triage():
		var tr_se: StatusEffectConfig = StatusEffectRegistry.get_effect(cfg.applies_status_effect_id)
		if tr_se != null and tr_se.tick_heal > 0.0:
			var total_h: int = int(roundf(tr_se.tick_heal * 3.0))
			pills.append({"text": "+%d HP / 3s" % total_h, "color": UiThemeFactory.COL_EMERALD})
		if cfg.cleanses_hostile_dots:
			pills.append({"text": "Cleanses DoTs", "color": Color(0.46, 0.98, 0.84, 1.0)})
		pills.append({"text": "6.0s Triage CD", "color": Color(0.48, 0.88, 1.0, 1.0)})
	if cfg.is_gadget():
		pills.append({"text": "12.0s Gadget CD", "color": UiThemeFactory.COL_AMBER})
		if cfg.targeting_mode == ItemConfig.TargetingMode.BALLISTIC_THROW:
			pills.append({"text": "Lob · %dpx" % int(cfg.throw_range_px), "color": Color(1.0, 0.72, 0.24, 1.0)})
		elif cfg.targeting_mode == ItemConfig.TargetingMode.GROUND_PLACE:
			pills.append({"text": "Place · %dpx" % int(cfg.throw_range_px), "color": UiThemeFactory.COL_EMERALD})
		match cfg.gadget_kind:
			"shale_blast_bomb":
				pills.append({"text": "55 AoE DMG (%dpx)" % int(cfg.effect_radius_px), "color": Color(1.0, 0.56, 0.24, 1.0)})
				pills.append({"text": "0.45s Stagger", "color": UiThemeFactory.COL_GOLD})
			"prism_signal_flare":
				pills.append({"text": "+5% Party DMG", "color": UiThemeFactory.COL_BOP})
				pills.append({"text": "15s Aura (%dpx)" % int(cfg.effect_radius_px), "color": Color(0.48, 0.88, 1.0, 1.0)})
			"field_repair_kit":
				pills.append({"text": "+35% Durability", "color": UiThemeFactory.COL_EMERALD})
			"clockwork_decoy":
				pills.append({"text": "5s Taunt (%dpx) · 90 HP" % int(cfg.effect_radius_px), "color": UiThemeFactory.COL_GOLD})
				pills.append({"text": "Boss-Immune", "color": UiThemeFactory.COL_TEXT_MUTED})
	if cfg.is_gathering_tool():
		if cfg.tool_tier <= 0:
			pills.append({"text": "Tier 0 Baseline", "color": UiThemeFactory.COL_TEXT_PRIMARY})
			pills.append({"text": "Unlocks Tier 0", "color": UiThemeFactory.COL_EMERALD})
		else:
			pills.append({"text": "Tier %d" % cfg.tool_tier, "color": UiThemeFactory.COL_GOLD})
			pills.append({"text": "Unlocks T0-T%d" % cfg.tool_tier, "color": Color(0.56, 0.86, 1.0, 1.0)})
			if cfg.tool_profession_id == "fishing":
				pills.append({"text": "+%.2fs Bite Window" % ProfessionService.get_fishing_bite_bonus_sec(cfg.tool_tier), "color": Color(0.46, 0.90, 1.0, 1.0)})
			else:
				var spd_pct: int = int(roundf((1.0 - ProfessionService.get_tool_channel_multiplier(cfg.tool_tier)) * 100.0))
				pills.append({"text": "-%d%% Channel" % spd_pct, "color": Color(0.46, 0.90, 1.0, 1.0)})
			var by_pct: int = int(roundf(ProfessionService.get_tool_bonus_yield_chance(cfg.tool_tier) * 100.0))
			pills.append({"text": "+%d%% Bonus Yield" % by_pct, "color": UiThemeFactory.COL_EMERALD})
	if cfg.is_recipe_scroll():
		var un_rec: RecipeConfig = RecipeRegistry.get_recipe(cfg.unlocks_recipe_id)
		if un_rec != null:
			pills.append({"text": ProfessionService.get_profession_display_name(un_rec.profession_id), "color": UiThemeFactory.COL_GOLD})
			pills.append({"text": "Req Lv %d" % un_rec.required_prof_level, "color": Color(0.56, 0.88, 1.0, 1.0)})
	if cfg.bonus_damage > 0.0:
		pills.append({"text": "+%d DMG" % int(cfg.bonus_damage), "color": UiThemeFactory.COL_GOLD})
	if cfg.bonus_hp > 0.0:
		pills.append({"text": "+%d HP" % int(cfg.bonus_hp), "color": UiThemeFactory.COL_EMERALD})
	if cfg.bonus_defense > 0.0:
		pills.append({"text": "+%d DEF" % int(cfg.bonus_defense), "color": Color(0.45, 0.85, 1.0, 1.0)})
	if cfg.is_combat_potion() and cfg.heal_amount > 0.0:
		pills.append({"text": "+%d HP Heal" % int(cfg.heal_amount), "color": UiThemeFactory.COL_EMERALD})
		if cfg.restore_mana_amount > 0.0:
			pills.append({"text": "+%d MP" % int(cfg.restore_mana_amount), "color": Color(0.42, 0.86, 1.0, 1.0)})
		if cfg.cleanses_hostile_dots:
			pills.append({"text": "Cleanses DoTs", "color": Color(0.46, 0.98, 0.84, 1.0)})
		pills.append({"text": "3.0s CD [Q]", "color": UiThemeFactory.COL_AMBER})
	if cfg.max_durability > 0:
		var cur_dur: int = inst.durability if inst != null else cfg.max_durability
		if cur_dur <= 0:
			pills.append({"text": "BROKEN (0/%d)" % cfg.max_durability, "color": UiThemeFactory.COL_DANGER})
		elif float(cur_dur) / float(cfg.max_durability) <= 0.30:
			pills.append({"text": "LOW DUR (%d/%d)" % [cur_dur, cfg.max_durability], "color": UiThemeFactory.COL_AMBER})

	var lines: Array[String] = []
	var is_bop: bool = cfg.is_bop or cfg.bind_type == ItemConfig.BindType.BOP
	if is_bop:
		lines.append("[color=%s][b][Bind on Pickup][/b][/color] — Untradeable (Personal Bank OK)" % HEX_VIOLET)
	if cfg.is_equippable() and not viewer_class_id.is_empty():
		var eq_check: Dictionary = InventoryService.can_class_equip(viewer_class_id, cfg)
		if not bool(eq_check.get("ok", false)):
			var allowed_str: String = InventoryService.get_allowed_classes_label(cfg)
			lines.append("[color=%s][b]Cannot Equip:[/b] %s[/color]" % [HEX_RED, _escape_bb(str(eq_check.get("reason", "")))])
			if not allowed_str.is_empty():
				lines.append("[color=%s]Usable by: [b]%s[/b][/color]" % [HEX_MUTED, _escape_bb(allowed_str)])
	if cfg.is_two_handed_weapon():
		lines.append("[color=%s]Two-Handed:[/color] Locks Offhand slot while equipped." % HEX_AMBER)
	elif cfg.weapon_type == ItemConfig.WeaponType.DAGGER:
		lines.append("[color=%s]Dual-Wield (Bandit/Trapper):[/color] Offhand grants [b]+35%% DMG[/b], full secondary stats, and [b]+9%% Attack Speed[/b]." % HEX_VIOLET)
	if cfg.is_bag_pack():
		lines.append("Equip in your [color=%s][b]Pack[/b][/color] slot to expand Backpack capacity to [color=%s][b]%d slots[/b][/color]." % [HEX_GOLD, HEX_GREEN, CharacterRecord.DEFAULT_BAG_CAPACITY + cfg.bag_bonus_slots])
	if cfg.is_maintenance_kit():
		lines.append("Use: Applies a [color=%s][b]20-minute[/b][/color] Maintenance Kit buff (max 1 active; [color=%s][b]persists through death[/b][/color])." % [HEX_CYAN, HEX_GREEN])
	if cfg.is_cooked_meal():
		lines.append("Use (Out of Combat): Restores [color=%s][b]%d HP[/b][/color] and grants [color=%s][b]Well-Fed (20m)[/b][/color] (max 1 meal; clears on death)." % [HEX_GREEN, int(cfg.heal_amount), HEX_GOLD])
	if cfg.is_first_aid_triage():
		var tr_se2: StatusEffectConfig = StatusEffectRegistry.get_effect(cfg.applies_status_effect_id)
		var tick_h: int = int(roundf(tr_se2.tick_heal)) if tr_se2 != null else 0
		var cln_txt: String = " and [color=%s][b]cleanses hostile DoTs[/b][/color]" % HEX_CYAN if cfg.cleanses_hostile_dots else ""
		lines.append("Use (Combat OK): Heals [color=%s][b]%d HP/s for 3s[/b][/color]%s on a separate [color=%s][b]6.0s[/b][/color] Triage cooldown (does not share [Q] Potion CD)." % [HEX_GREEN, tick_h, cln_txt, HEX_CYAN])
	if cfg.uses_world_targeting():
		var mode_verb: String = "Parabolic throw" if cfg.targeting_mode == ItemConfig.TargetingMode.BALLISTIC_THROW else "Ground placement (requires line of sight)"
		lines.append("Targeting: [color=%s][b]%s[/b][/color] — LMB/[G] confirm, RMB/Esc cancel ([color=%s]blocked in Safe Hubs[/color])." % [HEX_GOLD, mode_verb, HEX_AMBER])
	if cfg.is_gathering_tool():
		var prof_n: String = ProfessionService.get_profession_display_name(cfg.tool_profession_id)
		var tier_note: String = "Tier 0" if cfg.tool_tier <= 0 else "up to Tier %d" % cfg.tool_tier
		lines.append("Passive: Required in your [color=%s][b]Backpack[/b][/color] to gather [b]%s %s[/b] resources (never displaces your weapon)." % [HEX_GOLD, tier_note, _escape_bb(prof_n)])
	if cfg.is_recipe_scroll():
		var un_r2: RecipeConfig = RecipeRegistry.get_recipe(cfg.unlocks_recipe_id)
		if un_r2 != null:
			lines.append("Use: Permanently teaches [color=%s][b]%s[/b][/color] (%s Lv %d)." % [HEX_GOLD, _escape_bb(un_r2.display_name), ProfessionService.get_profession_display_name(un_r2.profession_id), un_r2.required_prof_level])
	if cfg.is_combat_potion() and cfg.heal_amount > 0.0:
		var use_extra: String = ""
		if cfg.restore_mana_amount > 0.0:
			use_extra += " and [color=%s][b]%d Mana[/b][/color]" % [HEX_CYAN, int(cfg.restore_mana_amount)]
		if cfg.cleanses_hostile_dots:
			use_extra += " and [color=%s][b]cleanses all hostile DoTs[/b][/color]" % HEX_CYAN
		lines.append("Use: Instantly restores [color=%s][b]%d HP[/b][/color]%s ([color=%s][b]3.0s[/b][/color] cooldown)." % [HEX_GREEN, int(cfg.heal_amount), use_extra, HEX_AMBER])
	if cfg.max_durability > 0:
		var cur_d: int = inst.durability if inst != null else cfg.max_durability
		if cur_d <= 0:
			lines.append("[color=%s][b]Broken:[/b] Grants no stats until repaired at Quartermaster.[/color]" % HEX_RED)
		else:
			lines.append("Durability: [b]%d / %d[/b]" % [cur_d, cfg.max_durability])
	if inst != null and inst.quantity > 1:
		lines.append("Stack: [b]%d / %d[/b]" % [inst.quantity, cfg.max_stack])
	if not cfg.description.is_empty():
		lines.append("[color=%s]\"%s\"[/color]" % [HEX_MUTED, _escape_bb(cfg.description)])
	if not action_hint.is_empty():
		var hint_hex: String = HEX_GOLD if action_hint.to_lower().contains("sell") else HEX_CYAN
		lines.append("[color=%s][b]%s[/b][/color]" % [hint_hex, _escape_bb(action_hint)])

	var footer_parts: Array[String] = ["Sell: %dg" % cfg.sell_value]
	if cfg.buy_price > 0:
		footer_parts.append("Vendor: %dg" % cfg.buy_price)
	if cfg.is_equippable():
		var classes_txt: String = InventoryService.get_allowed_classes_label(cfg)
		footer_parts.append(classes_txt if not classes_txt.is_empty() else "Equipable")
	elif is_bop:
		footer_parts.append("Untradeable")

	var rarity_col: Color = ItemConfig.get_rarity_color(cfg.rarity)
	show_rich(cfg.display_name, rarity_col, sub, pills, lines, "   ·   ".join(footer_parts), UiThemeFactory.COL_GOLD, rarity_col, cfg.icon)


static func show_skill(skill: SkillConfig, resolved: Dictionary, uses_mana: bool) -> void:
	if skill == null:
		hide_now()
		return
	var cd_val: float = float(resolved.get("cooldown", skill.cooldown))
	var dmg_val: float = float(resolved.get("damage", skill.base_damage))
	var mana_val: float = float(resolved.get("mana_cost", skill.mana_cost))
	var shield_val: float = float(resolved.get("shield", skill.shield_amount))
	var heal_val: float = float(resolved.get("heal", skill.heal_amount))
	var refund_val: float = float(resolved.get("mana_refund", skill.mana_refund_on_hit))

	var delivery_label: String = _get_delivery_label(skill)
	if skill.slot_index == 0:
		var is_ranged_b: bool = bool(resolved.get("is_ranged", false))
		var is_dw_b: bool = bool(resolved.get("is_dual_wield", false))
		var wtype_val: int = int(resolved.get("weapon_type", 0))
		var w_lbl_b: String = "Dual Daggers" if is_dw_b else ItemConfig.get_weapon_type_label(wtype_val as ItemConfig.WeaponType)
		delivery_label = ("%s · Ranged" if is_ranged_b else "%s · Melee") % (w_lbl_b if not w_lbl_b.is_empty() else "Unarmed")
	var sub: String = "Active Skill  ·  %s  ·  [%s]" % [delivery_label, skill.key_hint]

	var pills: Array[Dictionary] = []
	if dmg_val > 0.0:
		pills.append({"text": "%d DMG" % int(roundf(dmg_val)), "color": UiThemeFactory.COL_GOLD})
	if shield_val > 0.0:
		pills.append({"text": "%d SHIELD" % int(roundf(shield_val)), "color": Color(0.38, 0.90, 1.0, 1.0)})
	if heal_val > 0.0:
		pills.append({"text": "%d HEAL" % int(roundf(heal_val)), "color": UiThemeFactory.COL_EMERALD})
	if uses_mana and mana_val > 0.0:
		pills.append({"text": "%d MP" % int(mana_val), "color": Color(0.36, 0.84, 1.0, 1.0)})
	elif skill.slot_index == 0 and bool(resolved.get("is_ranged", false)):
		pills.append({"text": "0 MP", "color": Color(0.45, 0.92, 0.72, 1.0)})
	pills.append({"text": "%.2fs %s" % [cd_val, "Speed" if skill.slot_index == 0 else "CD"], "color": UiThemeFactory.COL_AMBER})
	if skill.windup_duration > 0.0:
		pills.append({"text": "%.2fs Cast" % skill.windup_duration, "color": UiThemeFactory.COL_BOP})

	var lines: Array[String] = []
	if dmg_val > 0.0:
		var bonus_note: String = ""
		if absf(dmg_val - skill.base_damage) >= 1.0:
			bonus_note = " [color=%s](base %d + gear/talents)[/color]" % [HEX_MUTED, int(roundf(skill.base_damage))]
		lines.append("Deals [color=%s][b]%d damage[/b][/color]%s." % [HEX_GOLD, int(roundf(dmg_val)), bonus_note])
	if skill.delivery_type == SkillConfig.DeliveryType.SELF_BUFF_BLOCK:
		lines.append("Raises shield for [color=%s][b]%.2fs[/b][/color], reducing frontal damage by [color=%s][b]%d%%[/b][/color] and staggering heavy charges." % [
			HEX_CYAN, skill.active_duration, HEX_GOLD, int(roundf(skill.block_damage_reduction * 100.0))
		])
	elif skill.delivery_type == SkillConfig.DeliveryType.TELEPORT_BLINK:
		lines.append("Teleports [color=%s][b]%d px[/b][/color] toward cursor. Cancels attack recovery and cast windups." % [HEX_CYAN, int(roundf(skill.blink_distance))])
	elif skill.delivery_type == SkillConfig.DeliveryType.DISENGAGE_VAULT:
		lines.append("Vaults backward away from cursor with brief [color=%s][b]Bump Immunity[/b][/color]." % HEX_CYAN)
	elif skill.delivery_type == SkillConfig.DeliveryType.PLACE_TRAP:
		lines.append("Deploys on the ground below. Arms in [color=%s][b]%.1fs[/b][/color], lasts [color=%s][b]%.0fs[/b][/color] (max [b]3[/b] active)." % [
			HEX_AMBER, skill.trap_arm_sec, HEX_GOLD, skill.trap_lifetime_sec
		])
	if shield_val > 0.0:
		lines.append("Grants [color=%s][b]%d Shield[/b][/color] absorb for [b]%.1fs[/b] (self or lowest-HP ally)." % [HEX_CYAN, int(roundf(shield_val)), skill.shield_duration])
	if heal_val > 0.0:
		lines.append("Restores [color=%s][b]%d HP[/b][/color] to self and nearby party allies." % [HEX_GREEN, int(roundf(heal_val))])
	if refund_val > 0.0:
		lines.append("Restores [color=%s][b]+%d Mana[/b][/color] on valid enemy hit." % [HEX_CYAN, int(roundf(refund_val))])
	if skill.grants_chi_empowerment:
		lines.append("On hit, grants [color=%s][b]Chi Empowerment[/b][/color] ([b]+25%%[/b] next Spirit Barrier or Mending Pulse)." % HEX_GOLD)
	if skill.stagger_duration > 0.0:
		lines.append("[color=%s][b]Stagger:[/b][/color] Interrupts and stuns target for [b]%.2fs[/b]." % [HEX_AMBER, skill.stagger_duration])
	if skill.delivery_type == SkillConfig.DeliveryType.TAUNT_AOE or skill.taunt_duration > 0.0:
		lines.append("[color=%s][b]Taunt:[/b][/color] Forces nearby enemies to attack you for [b]%.1fs[/b] ([b]115%%[/b] top threat)." % [HEX_AMBER, skill.taunt_duration])
	if skill.backstab_bonus_pct > 0.0:
		lines.append("[color=%s][b]Backstab:[/b][/color] Deals [color=%s][b]+%d%%[/b][/color] bonus damage when striking from behind." % [HEX_RED, HEX_GOLD, int(roundf(skill.backstab_bonus_pct * 100.0))])
	if skill.bleed_bonus_pct > 0.0:
		lines.append("Deals [color=%s][b]+%d%%[/b][/color] bonus damage against [color=%s][b]Bleeding[/b][/color] targets." % [HEX_GOLD, int(roundf(skill.bleed_bonus_pct * 100.0)), HEX_RED])
	if skill.grants_bump_immunity and skill.delivery_type != SkillConfig.DeliveryType.DISENGAGE_VAULT:
		lines.append("Grants brief [color=%s][b]Bump Immunity[/b][/color] against enemy contact damage." % HEX_CYAN)
	for status_id: String in skill.applies_status_ids:
		var scfg: StatusEffectConfig = StatusEffectRegistry.get_effect(status_id)
		if scfg != null:
			var sc_hex: String = "#" + scfg.badge_color.to_html(false)
			var extra: String = ""
			if scfg.damage_taken_multiplier > 1.01:
				extra = " ([b]+%d%% Armor Shred[/b])" % int(roundf((scfg.damage_taken_multiplier - 1.0) * 100.0))
			elif scfg.is_root:
				extra = " ([b]Root[/b])"
			elif scfg.is_stealth:
				extra = " ([b]+50%% Ambush[/b] opener, drops aggro)"
			elif scfg.tick_damage > 0.0:
				extra = " ([b]%d/tick[/b])" % int(roundf(scfg.tick_damage))
			elif scfg.tick_heal > 0.0:
				extra = " ([b]+%d HP/tick[/b])" % int(roundf(scfg.tick_heal))
			lines.append("Applies [color=%s][b]%s[/b][/color] for [b]%.1fs[/b]%s." % [sc_hex, _escape_bb(scfg.display_name), scfg.duration_sec, extra])

	var footer: String = "Usable Mid-Air" if skill.can_use_midair else "Ground Only"
	if absf(cd_val - skill.cooldown) >= 0.02:
		footer += "  ·  Base CD %.2fs" % skill.cooldown
	show_rich(skill.display_name, Color(0.96, 0.98, 1.0, 1.0), sub, pills, lines, footer, UiThemeFactory.COL_TEXT_MUTED, Color(0.42, 0.74, 1.0, 0.94), skill.icon)


static func show_status(cfg: StatusEffectConfig, remaining_sec: float, stacks: int) -> void:
	if cfg == null:
		hide_now()
		return
	var cat_names: Array[String] = ["Buff", "Debuff", "Damage Over Time", "Heal Over Time", "Stealth"]
	var c_idx: int = clampi(int(cfg.category), 0, cat_names.size() - 1)
	var sub: String = "%s  ·  %.1fs remaining" % [cat_names[c_idx], maxf(0.0, remaining_sec)]

	var pills: Array[Dictionary] = [{"text": "%.1fs" % maxf(0.0, remaining_sec), "color": cfg.badge_color}]
	if stacks > 1:
		pills.append({"text": "x%d Stacks" % stacks, "color": UiThemeFactory.COL_GOLD})

	var lines: Array[String] = []
	if cfg.tick_damage > 0.0 and cfg.tick_interval_sec > 0.0:
		lines.append("Deals [color=%s][b]%d damage[/b][/color] every [b]%.1fs[/b]." % [HEX_RED, int(roundf(cfg.tick_damage * float(maxi(1, stacks)))), cfg.tick_interval_sec])
	if cfg.tick_heal > 0.0 and cfg.tick_interval_sec > 0.0:
		lines.append("Restores [color=%s][b]%d HP[/b][/color] every [b]%.1fs[/b]." % [HEX_GREEN, int(roundf(cfg.tick_heal * float(maxi(1, stacks)))), cfg.tick_interval_sec])
	if cfg.move_speed_multiplier < 0.99:
		lines.append("Reduces movement speed by [color=%s][b]%d%%[/b][/color]." % [HEX_CYAN, int(roundf((1.0 - cfg.move_speed_multiplier) * 100.0))])
	if cfg.damage_taken_multiplier > 1.01:
		lines.append("[color=%s][b]Armor Shred:[/b][/color] Target takes [color=%s][b]+%d%%[/b][/color] damage from all sources." % [HEX_VIOLET, HEX_GOLD, int(roundf((cfg.damage_taken_multiplier - 1.0) * 100.0))])
	if cfg.is_root:
		lines.append("[color=%s][b]Rooted:[/b][/color] Unable to move horizontally." % HEX_AMBER)
	if cfg.is_stealth:
		lines.append("[color=%s][b]Stealthed:[/b][/color] Drops enemy aggro; opening attack gains [color=%s][b]+50%% Ambush[/b][/color] damage." % [HEX_VIOLET, HEX_GOLD])
	if cfg.is_maintenance_kit:
		var rem_m: int = int(remaining_sec / 60.0)
		var rem_s: int = int(fmod(remaining_sec, 60.0))
		sub = "Maintenance Kit  ·  %dm %02ds left" % [rem_m, rem_s]
		pills.clear()
		if cfg.bonus_melee_damage > 0.0:
			pills.append({"text": "+%d Melee DMG" % int(cfg.bonus_melee_damage), "color": UiThemeFactory.COL_GOLD})
			lines.append("Increases Melee attack & skill damage by [color=%s][b]+%d[/b][/color]." % [HEX_GOLD, int(cfg.bonus_melee_damage)])
		if cfg.bonus_ranged_damage > 0.0:
			pills.append({"text": "+%d Ranged/Staff DMG" % int(cfg.bonus_ranged_damage), "color": UiThemeFactory.COL_AMBER})
			lines.append("Increases Bow, Wand, and 2H Staff damage by [color=%s][b]+%d[/b][/color]." % [HEX_AMBER, int(cfg.bonus_ranged_damage)])
		if cfg.bonus_spell_heal_power > 0.0:
			pills.append({"text": "+%d Spell/Heal" % int(cfg.bonus_spell_heal_power), "color": UiThemeFactory.COL_BOP})
			lines.append("Increases Spell damage, Shields, and Healing by [color=%s][b]+%d[/b][/color]." % [HEX_VIOLET, int(cfg.bonus_spell_heal_power)])
		if cfg.bonus_defense > 0.0:
			pills.append({"text": "+%d DEF" % int(cfg.bonus_defense), "color": Color(0.45, 0.85, 1.0, 1.0)})
			lines.append("Increases Defense by [color=%s][b]+%d[/b][/color]." % [HEX_CYAN, int(cfg.bonus_defense)])
		if cfg.bonus_max_hp > 0.0:
			pills.append({"text": "+%d Max HP" % int(cfg.bonus_max_hp), "color": UiThemeFactory.COL_EMERALD})
			lines.append("Increases Maximum HP by [color=%s][b]+%d[/b][/color]." % [HEX_GREEN, int(cfg.bonus_max_hp)])
		if cfg.bonus_max_mana > 0.0:
			pills.append({"text": "+%d Max MP" % int(cfg.bonus_max_mana), "color": Color(0.42, 0.86, 1.0, 1.0)})
			lines.append("Increases Maximum Mana by [color=%s][b]+%d[/b][/color]." % [HEX_CYAN, int(cfg.bonus_max_mana)])
		lines.append("[color=%s]Persists through death and corpse runs.[/color]" % HEX_MUTED)
	if cfg.is_well_fed:
		if cfg.bonus_max_hp > 0.0:
			pills.append({"text": "+%d Max HP" % int(cfg.bonus_max_hp), "color": UiThemeFactory.COL_EMERALD})
			lines.append("Increases Maximum HP by [color=%s][b]+%d[/b][/color]." % [HEX_GREEN, int(cfg.bonus_max_hp)])
		if cfg.bonus_max_mana > 0.0:
			pills.append({"text": "+%d Max MP" % int(cfg.bonus_max_mana), "color": Color(0.42, 0.86, 1.0, 1.0)})
			lines.append("Increases Maximum Mana by [color=%s][b]+%d[/b][/color]." % [HEX_CYAN, int(cfg.bonus_max_mana)])
		if cfg.bonus_all_damage > 0.0:
			pills.append({"text": "+%d DMG/Spell" % int(cfg.bonus_all_damage), "color": UiThemeFactory.COL_GOLD})
			lines.append("Increases all Melee, Ranged, and Spell/Heal power by [color=%s][b]+%d[/b][/color]." % [HEX_GOLD, int(cfg.bonus_all_damage)])
		if cfg.bonus_ooc_hp_regen > 0.0:
			pills.append({"text": "+%.1f OOC HP/s" % cfg.bonus_ooc_hp_regen, "color": Color(0.54, 0.98, 0.72, 1.0)})
			lines.append("Increases Out-of-Combat HP regeneration by [color=%s][b]+%.1f/s[/b][/color]." % [HEX_GREEN, cfg.bonus_ooc_hp_regen])
		lines.append("[color=%s]Well-Fed meal buff (max 1 active; clears on death).[/color]" % HEX_MUTED)
	if cfg.is_triage_hot and cfg.tick_heal > 0.0:
		pills.append({"text": "+%d HP / %.0fs" % [int(cfg.tick_heal), cfg.tick_interval_sec], "color": UiThemeFactory.COL_EMERALD})
		lines.append("First Aid field triage restoring [color=%s][b]%d HP[/b][/color] every %.0fs." % [HEX_GREEN, int(cfg.tick_heal), cfg.tick_interval_sec])

	show_rich(cfg.display_name, cfg.badge_color, sub, pills, lines, "", UiThemeFactory.COL_TEXT_MUTED, cfg.badge_color)


static func show_talent(cfg: TalentConfig, current_rank: int) -> void:
	if cfg == null:
		hide_now()
		return
	var sub: String = "%s Specialization  ·  Talent" % cfg.tree_name
	var title_col: Color = UiThemeFactory.COL_EMERALD if current_rank > 0 else UiThemeFactory.COL_GOLD
	var pills: Array[Dictionary] = [{"text": "Rank %d / %d" % [current_rank, cfg.max_rank], "color": title_col}]

	var lines: Array[String] = []
	if not cfg.description.is_empty():
		lines.append(_escape_bb(cfg.description))
	if cfg.damage_pct_per_rank != 0.0:
		lines.append("Per Rank: [color=%s][b]+%d%% Damage[/b][/color] (Current: [b]+%d%%[/b])" % [
			HEX_GOLD, int(roundf(cfg.damage_pct_per_rank * 100.0)), int(roundf(cfg.damage_pct_per_rank * float(current_rank) * 100.0))
		])
	if cfg.cooldown_flat_per_rank != 0.0:
		lines.append("Per Rank: [color=%s][b]%.2fs Cooldown[/b][/color] (Current: [b]%.2fs[/b])" % [
			HEX_AMBER, cfg.cooldown_flat_per_rank, cfg.cooldown_flat_per_rank * float(current_rank)
		])
	if cfg.shield_pct_per_rank != 0.0:
		lines.append("Per Rank: [color=%s][b]+%d%% Shield Absorb[/b][/color]" % [HEX_CYAN, int(roundf(cfg.shield_pct_per_rank * 100.0))])
	if cfg.heal_pct_per_rank != 0.0:
		lines.append("Per Rank: [color=%s][b]+%d%% Healing[/b][/color]" % [HEX_GREEN, int(roundf(cfg.heal_pct_per_rank * 100.0))])
	if cfg.mana_refund_flat_per_rank != 0.0:
		lines.append("Per Rank: [color=%s][b]+%d Mana Refund[/b][/color]" % [HEX_CYAN, int(roundf(cfg.mana_refund_flat_per_rank))])

	var footer: String = "Max Rank Reached" if current_rank >= cfg.max_rank else "Spend 1 Talent Point to upgrade"
	show_rich(cfg.display_name, title_col, sub, pills, lines, footer, UiThemeFactory.COL_TEXT_MUTED, title_col)


static func _get_delivery_label(skill: SkillConfig) -> String:
	match skill.delivery_type:
		SkillConfig.DeliveryType.MELEE_ARC:
			return "Melee"
		SkillConfig.DeliveryType.SELF_BUFF_BLOCK:
			return "Active Guard"
		SkillConfig.DeliveryType.DASH_MELEE:
			return "Melee Dash"
		SkillConfig.DeliveryType.PROJECTILE:
			return "Ranged"
		SkillConfig.DeliveryType.TELEPORT_BLINK:
			return "Mobility"
		SkillConfig.DeliveryType.GROUND_AOE:
			return "Area"
		SkillConfig.DeliveryType.SHIELD_ALLY:
			return "Barrier"
		SkillConfig.DeliveryType.HEAL_PULSE:
			return "Heal"
		SkillConfig.DeliveryType.TAUNT_AOE:
			return "Taunt"
		SkillConfig.DeliveryType.SELF_STATUS:
			return "Stealth"
		SkillConfig.DeliveryType.DISENGAGE_VAULT:
			return "Evasive Vault"
		SkillConfig.DeliveryType.PLACE_TRAP:
			return "Deployable Trap"
		SkillConfig.DeliveryType.HOT_ALLY:
			return "Heal Over Time"
		SkillConfig.DeliveryType.SOUL_SIPHON:
			return "Drain & Heal"
		_:
			return "Ability"


static func _escape_bb(raw: String) -> String:
	return raw.replace("[", "[lb]")

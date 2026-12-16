class_name TooltipOverlay
extends CanvasLayer
## Unified client-only hover tooltip overlay (Slice 0.6c / polished in 0.6d).
## High-opacity dark slate backing (~0.97 alpha), dynamic rarity/category border accent,
## crisp section dividers, screen-edge clamping, and strictly mouse_filter = IGNORE.

static var _instance: TooltipOverlay = null

const CURSOR_OFFSET: Vector2 = Vector2(14.0, 14.0)
const SCREEN_MARGIN: float = 10.0

@onready var _panel: PanelContainer = $TooltipPanel
@onready var _title_label: Label = $TooltipPanel/VBox/TitleLabel
@onready var _sub_label: Label = $TooltipPanel/VBox/SubtitleLabel
@onready var _sep_top: HSeparator = $TooltipPanel/VBox/SepTop
@onready var _body_label: Label = $TooltipPanel/VBox/BodyLabel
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
	if _panel != null:
		_panel.visible = false
		_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_apply_border_accent(Color(0.56, 0.66, 0.82, 0.95))


func _exit_tree() -> void:
	if _instance == self:
		_instance = null


func _process(_delta: float) -> void:
	if _panel != null and _panel.visible:
		_reposition_to_mouse()


func _apply_border_accent(accent: Color) -> void:
	if _panel == null:
		return
	var sb: StyleBoxFlat = UiThemeFactory.make_box(
		Color(0.045, 0.055, 0.085, 0.97),
		Color(accent.r, accent.g, accent.b, 0.92),
		2, 5, 11, 9
	)
	_panel.add_theme_stylebox_override(&"panel", sb)


func _reposition_to_mouse() -> void:
	var vp: Viewport = get_viewport()
	if vp == null or _panel == null:
		return
	var vp_size: Vector2 = vp.get_visible_rect().size
	var mouse_pos: Vector2 = vp.get_mouse_position()
	_panel.reset_size()
	var psize: Vector2 = _panel.size
	var target: Vector2 = mouse_pos + CURSOR_OFFSET
	if target.x + psize.x + SCREEN_MARGIN > vp_size.x:
		target.x = mouse_pos.x - psize.x - 10.0
	if target.y + psize.y + SCREEN_MARGIN > vp_size.y:
		target.y = mouse_pos.y - psize.y - 10.0
	target.x = clampf(target.x, SCREEN_MARGIN, maxf(SCREEN_MARGIN, vp_size.x - psize.x - SCREEN_MARGIN))
	target.y = clampf(target.y, SCREEN_MARGIN, maxf(SCREEN_MARGIN, vp_size.y - psize.y - SCREEN_MARGIN))
	_panel.position = target


static func hide_now() -> void:
	if is_instance_valid(_instance) and _instance._panel != null:
		_instance._panel.visible = false


static func show_raw(
	title: String,
	title_color: Color,
	subtitle: String,
	body_lines: Array[String],
	footer: String = "",
	footer_color: Color = Color(1.0, 0.86, 0.36, 1.0),
	border_accent: Color = Color(0.56, 0.66, 0.82, 0.95)
) -> void:
	if not is_instance_valid(_instance) or _instance._panel == null:
		return
	_instance._apply_border_accent(border_accent)
	_instance._title_label.text = title
	_instance._title_label.modulate = title_color
	_instance._sub_label.text = subtitle
	_instance._sub_label.visible = not subtitle.is_empty()
	_instance._body_label.text = "\n".join(body_lines)
	_instance._body_label.visible = not body_lines.is_empty()
	_instance._sep_top.visible = not body_lines.is_empty()
	_instance._footer_label.text = footer
	_instance._footer_label.modulate = footer_color
	_instance._footer_label.visible = not footer.is_empty()
	_instance._sep_bottom.visible = not footer.is_empty()
	_instance._panel.visible = true
	_instance._reposition_to_mouse()


static func show_item(cfg: ItemConfig, inst: ItemInstance = null) -> void:
	if cfg == null:
		hide_now()
		return
	var rarity_names: Array[String] = ["Common", "Uncommon", "Rare", "Epic"]
	var r_idx: int = clampi(int(cfg.rarity), 0, rarity_names.size() - 1)
	var type_names: Array[String] = ["Weapon", "Armor", "Consumable", "Material"]
	var t_idx: int = clampi(int(cfg.item_type), 0, type_names.size() - 1)
	var slot_part: String = "  ·  %s" % cfg.get_slot_key().capitalize() if cfg.is_equippable() else ""
	var sub: String = "%s %s%s" % [rarity_names[r_idx], type_names[t_idx], slot_part]

	var lines: Array[String] = []
	if cfg.is_bop or cfg.bind_type == ItemConfig.BindType.BOP:
		lines.append("[Bind on Pickup] — Untradeable (Personal Bank OK)")
	if cfg.bonus_damage > 0.0:
		lines.append("+%d Attack / Spell Damage" % int(cfg.bonus_damage))
	if cfg.bonus_hp > 0.0:
		lines.append("+%d Max HP" % int(cfg.bonus_hp))
	if cfg.bonus_defense > 0.0:
		lines.append("+%d Defense" % int(cfg.bonus_defense))
	if cfg.heal_amount > 0.0:
		lines.append("Use: Restores %d HP (3.0s CD)" % int(cfg.heal_amount))
	if cfg.max_durability > 0:
		var cur_dur: int = inst.durability if inst != null else cfg.max_durability
		var broken_str: String = "  [BROKEN — No stats!]" if cur_dur <= 0 else ""
		lines.append("Durability: %d / %d%s" % [cur_dur, cfg.max_durability, broken_str])
	if inst != null and inst.quantity > 1:
		lines.append("Stack: %d / %d" % [inst.quantity, cfg.max_stack])
	if not cfg.description.is_empty():
		lines.append("\"%s\"" % cfg.description)

	var footer: String = "Sell Value: %dg" % cfg.sell_value
	if cfg.buy_price > 0:
		footer += "   |   Vendor: %dg" % cfg.buy_price
	var rarity_col: Color = ItemConfig.get_rarity_color(cfg.rarity)
	show_raw(cfg.display_name, rarity_col, sub, lines, footer, UiThemeFactory.COL_GOLD, rarity_col)


static func show_skill(skill: SkillConfig, resolved: Dictionary, uses_mana: bool) -> void:
	if skill == null:
		hide_now()
		return
	var cd_val: float = float(resolved.get("cooldown", skill.cooldown))
	var dmg_val: float = float(resolved.get("damage", skill.base_damage))
	var shield_val: float = float(resolved.get("shield", skill.shield_amount))
	var heal_val: float = float(resolved.get("heal", skill.heal_amount))
	var refund_val: float = float(resolved.get("mana_refund", skill.mana_refund_on_hit))

	var meta_parts: Array[String] = ["[%s]" % skill.key_hint, "%.2fs CD" % cd_val]
	if uses_mana and skill.mana_cost > 0.0:
		meta_parts.append("%d Mana" % int(skill.mana_cost))
	if skill.windup_duration > 0.0:
		meta_parts.append("%.2fs Cast" % skill.windup_duration)
	var sub: String = "  ·  ".join(meta_parts)

	var lines: Array[String] = []
	if dmg_val > 0.0:
		var dmg_line: String = "Damage: %d" % int(roundf(dmg_val))
		if absf(dmg_val - skill.base_damage) >= 1.0:
			dmg_line += " (base %d + gear/talents)" % int(roundf(skill.base_damage))
		lines.append(dmg_line)
	if skill.delivery_type == SkillConfig.DeliveryType.SELF_BUFF_BLOCK:
		lines.append("Blocks frontal attacks for %.2fs (-%d%% damage)" % [skill.active_duration, int(roundf(skill.block_damage_reduction * 100.0))])
	elif skill.delivery_type == SkillConfig.DeliveryType.TELEPORT_BLINK:
		lines.append("Blinks %d px in aim direction (cancels recovery/cast)" % int(roundf(skill.blink_distance)))
	elif skill.delivery_type == SkillConfig.DeliveryType.DISENGAGE_VAULT:
		lines.append("Vaults backward away from cursor with brief bump immunity")
	elif skill.delivery_type == SkillConfig.DeliveryType.PLACE_TRAP:
		lines.append("Arms in %.1fs; lasts %.0fs (max 3 active traps)" % [skill.trap_arm_sec, skill.trap_lifetime_sec])
	if shield_val > 0.0:
		lines.append("Shield Absorb: %d (%.1fs)" % [int(roundf(shield_val)), skill.shield_duration])
	if heal_val > 0.0:
		lines.append("Heal: %d" % int(roundf(heal_val)))
	if refund_val > 0.0:
		lines.append("Restores +%d Mana on hit" % int(roundf(refund_val)))
	if skill.grants_chi_empowerment:
		lines.append("Grants Chi Empowerment (+25%% next Barrier/Heal) on hit")
	if skill.stagger_duration > 0.0:
		lines.append("Staggers target for %.2fs" % skill.stagger_duration)
	if skill.delivery_type == SkillConfig.DeliveryType.TAUNT_AOE or skill.taunt_duration > 0.0:
		lines.append("Taunts nearby enemies for %.1fs (115%% top threat)" % skill.taunt_duration)
	if skill.backstab_bonus_pct > 0.0:
		lines.append("+%d%% Backstab damage from behind" % int(roundf(skill.backstab_bonus_pct * 100.0)))
	if skill.bleed_bonus_pct > 0.0:
		lines.append("+%d%% damage vs. Bleeding targets" % int(roundf(skill.bleed_bonus_pct * 100.0)))
	if skill.grants_bump_immunity:
		lines.append("Grants brief contact/bump immunity")
	for status_id: String in skill.applies_status_ids:
		var scfg: StatusEffectConfig = StatusEffectRegistry.get_effect(status_id)
		if scfg != null:
			lines.append("Applies %s (%.1fs)" % [scfg.display_name, scfg.duration_sec])

	show_raw(skill.display_name, Color(0.95, 0.98, 1.0, 1.0), sub, lines, "", UiThemeFactory.COL_GOLD, Color(0.42, 0.72, 1.0, 0.92))


static func show_status(cfg: StatusEffectConfig, remaining_sec: float, stacks: int) -> void:
	if cfg == null:
		hide_now()
		return
	var stack_str: String = " x%d" % stacks if stacks > 1 else ""
	var sub: String = "%.1fs remaining%s" % [maxf(0.0, remaining_sec), stack_str]
	var lines: Array[String] = []
	if cfg.tick_damage > 0.0 and cfg.tick_interval_sec > 0.0:
		lines.append("Deals %d damage every %.1fs" % [int(roundf(cfg.tick_damage * float(maxi(1, stacks)))), cfg.tick_interval_sec])
	if cfg.tick_heal > 0.0 and cfg.tick_interval_sec > 0.0:
		lines.append("Heals %d HP every %.1fs" % [int(roundf(cfg.tick_heal * float(maxi(1, stacks)))), cfg.tick_interval_sec])
	if cfg.move_speed_multiplier < 0.99:
		lines.append("Movement speed -%d%%" % int(roundf((1.0 - cfg.move_speed_multiplier) * 100.0)))
	if cfg.damage_taken_multiplier > 1.01:
		lines.append("Armor Shred: +%d%% damage taken from all sources" % int(roundf((cfg.damage_taken_multiplier - 1.0) * 100.0)))
	if cfg.is_root:
		lines.append("Rooted in place")
	if cfg.is_stealth:
		lines.append("Stealthed: drops aggro, empowers opening attack")
	show_raw(cfg.display_name, cfg.badge_color, sub, lines, "", UiThemeFactory.COL_GOLD, cfg.badge_color)


static func show_talent(cfg: TalentConfig, current_rank: int) -> void:
	if cfg == null:
		hide_now()
		return
	var sub: String = "%s Spec  ·  Rank %d / %d" % [cfg.tree_name, current_rank, cfg.max_rank]
	var lines: Array[String] = []
	if not cfg.description.is_empty():
		lines.append(cfg.description)
	if cfg.damage_pct_per_rank != 0.0:
		lines.append("Per Rank: +%d%% Damage (Current: +%d%%)" % [int(roundf(cfg.damage_pct_per_rank * 100.0)), int(roundf(cfg.damage_pct_per_rank * float(current_rank) * 100.0))])
	if cfg.cooldown_flat_per_rank != 0.0:
		lines.append("Per Rank: %.2fs Cooldown (Current: %.2fs)" % [cfg.cooldown_flat_per_rank, cfg.cooldown_flat_per_rank * float(current_rank)])
	if cfg.shield_pct_per_rank != 0.0:
		lines.append("Per Rank: +%d%% Shield Absorb" % int(roundf(cfg.shield_pct_per_rank * 100.0)))
	if cfg.heal_pct_per_rank != 0.0:
		lines.append("Per Rank: +%d%% Healing" % int(roundf(cfg.heal_pct_per_rank * 100.0)))
	if cfg.mana_refund_flat_per_rank != 0.0:
		lines.append("Per Rank: +%d Mana Refund" % int(roundf(cfg.mana_refund_flat_per_rank)))
	var title_col: Color = UiThemeFactory.COL_EMERALD if current_rank > 0 else UiThemeFactory.COL_GOLD
	show_raw(cfg.display_name, title_col, sub, lines, "", UiThemeFactory.COL_GOLD, title_col)

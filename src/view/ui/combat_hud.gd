class_name CombatHud
extends CanvasLayer
## Client-only compact combat HUD (Slice 0.6e icon-based ability bar).
## Displays HP bar + Spirit Barrier shield overlay, Mana bar (hidden for non-Mana classes),
## XP bar, unified Cast / Gather channel bar, sleek 48x48 pixel-art icon slots + dedicated [Q]
## Potion slot, contextual empowerment border glows, and panel shortcuts (M/C/T/I).

signal toggle_inventory_requested()
signal toggle_map_requested()
signal toggle_crafting_requested()
signal toggle_talents_requested()

const SLOT_SIZE_PX: float = 48.0

var _class_config: ClassConfig = null
var _local_peer_id: int = 0
var _talent_ranks: Dictionary = {}
var _equip_bonus_damage: float = 0.0
var _hovering_status_tooltip: bool = false
var _hovered_slot_idx: int = -1
var _hovered_potion_slot: bool = false
var _last_player_status_sig: String = ""
var _last_boss_status_sig: String = ""

# Cached slot border styles
var _sb_normal: StyleBoxFlat = null
var _sb_hover: StyleBoxFlat = null
var _sb_glow_gold: StyleBoxFlat = null
var _sb_glow_violet: StyleBoxFlat = null
var _sb_glow_cyan: StyleBoxFlat = null
var _sb_glow_ember: StyleBoxFlat = null

@onready var _boss_container: Control = $TopCenterBoss
@onready var _boss_title_label: Label = $TopCenterBoss/BossPanel/VBox/BossTitleLabel
@onready var _boss_hp_bar: ProgressBar = $TopCenterBoss/BossPanel/VBox/BossHpBar
@onready var _boss_hp_label: Label = $TopCenterBoss/BossPanel/VBox/BossHpBar/BossHpLabel
@onready var _boss_alert_label: Label = $TopCenterBoss/BossPanel/VBox/BossAlertLabel
@onready var _boss_aggro_label: Label = $TopCenterBoss/BossPanel/VBox/BossMetaRow/BossAggroLabel
@onready var _boss_status_row: HBoxContainer = $TopCenterBoss/BossPanel/VBox/BossMetaRow/BossStatusRow

@onready var _player_status_row: HBoxContainer = $BottomCenter/Panel/VBox/PlayerStatusRow
@onready var _header_label: Label = $BottomCenter/Panel/VBox/HeaderLabel
@onready var _hp_bar: ProgressBar = $BottomCenter/Panel/VBox/HpBar
@onready var _shield_overlay: ColorRect = $BottomCenter/Panel/VBox/HpBar/ShieldOverlay
@onready var _hp_label: Label = $BottomCenter/Panel/VBox/HpBar/HpLabel
@onready var _mana_bar: ProgressBar = $BottomCenter/Panel/VBox/ManaBar
@onready var _mana_label: Label = $BottomCenter/Panel/VBox/ManaBar/ManaLabel
@onready var _xp_bar: ProgressBar = $BottomCenter/Panel/VBox/XpBar
@onready var _xp_label: Label = $BottomCenter/Panel/VBox/XpBar/XpLabel
@onready var _cast_bar: ProgressBar = $BottomCenter/Panel/VBox/CastBar
@onready var _cast_label: Label = $BottomCenter/Panel/VBox/CastBar/CastLabel
@onready var _hotbar_box: HBoxContainer = $BottomCenter/Panel/VBox/Hotbar
@onready var _potion_slot: Panel = $BottomCenter/Panel/VBox/Hotbar/PotionSlot
@onready var _potion_icon: TextureRect = $BottomCenter/Panel/VBox/Hotbar/PotionSlot/IconRect
@onready var _potion_cd_fill: ColorRect = $BottomCenter/Panel/VBox/Hotbar/PotionSlot/CooldownFill
@onready var _potion_key_lbl: Label = $BottomCenter/Panel/VBox/Hotbar/PotionSlot/KeyLabel
@onready var _potion_count_lbl: Label = $BottomCenter/Panel/VBox/Hotbar/PotionSlot/CountLabel
@onready var _potion_cd_lbl: Label = $BottomCenter/Panel/VBox/Hotbar/PotionSlot/CooldownLabel
@onready var _gold_label: Label = $BottomCenter/Panel/VBox/UtilityRow/GoldLabel
@onready var _map_button: Button = $BottomCenter/Panel/VBox/UtilityRow/MapButton
@onready var _craft_button: Button = $BottomCenter/Panel/VBox/UtilityRow/CraftButton
@onready var _talent_button: Button = $BottomCenter/Panel/VBox/UtilityRow/TalentButton
@onready var _bag_button: Button = $BottomCenter/Panel/VBox/UtilityRow/BagButton

var _slot_panels: Array[Panel] = []
var _slot_icons: Array[TextureRect] = []
var _slot_keys: Array[Label] = []
var _slot_costs: Array[Label] = []
var _slot_cd_fills: Array[ColorRect] = []
var _slot_cd_labels: Array[Label] = []


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		visible = false
		return

	visible = false
	UiThemeFactory.apply_theme(self)
	_build_slot_styles()
	_style_progress_bar(_hp_bar, Color(0.84, 0.22, 0.26, 1.0))
	_style_progress_bar(_mana_bar, Color(0.24, 0.54, 0.96, 1.0))
	_style_progress_bar(_xp_bar, Color(0.58, 0.38, 0.92, 1.0))
	_style_progress_bar(_cast_bar, Color(0.94, 0.66, 0.20, 1.0))
	_style_progress_bar(_boss_hp_bar, Color(0.80, 0.20, 0.50, 1.0))
	_boss_container.visible = false
	_boss_alert_label.visible = false
	_cast_bar.visible = false
	_shield_overlay.visible = false

	for lbl: Control in [_header_label, _hp_label, _mana_label, _xp_label, _cast_label, _boss_title_label, _boss_hp_label, _boss_alert_label, _boss_aggro_label, _gold_label]:
		UiThemeFactory.apply_hud_outline(lbl, 2)
	for btn: Button in [_map_button, _craft_button, _talent_button, _bag_button]:
		btn.focus_mode = Control.FOCUS_NONE

	_map_button.pressed.connect(func() -> void: _map_button.release_focus(); toggle_map_requested.emit())
	_craft_button.pressed.connect(func() -> void: _craft_button.release_focus(); toggle_crafting_requested.emit())
	_talent_button.pressed.connect(func() -> void: _talent_button.release_focus(); toggle_talents_requested.emit())
	_bag_button.pressed.connect(func() -> void: _bag_button.release_focus(); toggle_inventory_requested.emit())

	_cache_hotbar_nodes()
	_setup_potion_slot()


func _build_slot_styles() -> void:
	_sb_normal = UiThemeFactory.make_box(Color(0.06, 0.075, 0.11, 0.96), Color(0.26, 0.33, 0.46, 0.92), 1, 4, 0, 0)
	_sb_hover = UiThemeFactory.make_box(Color(0.10, 0.13, 0.19, 0.98), Color(0.56, 0.74, 0.98, 0.98), 2, 4, 0, 0)
	_sb_glow_gold = UiThemeFactory.make_box(Color(0.16, 0.13, 0.05, 0.98), Color(1.0, 0.84, 0.28, 1.0), 2, 4, 0, 0)
	_sb_glow_violet = UiThemeFactory.make_box(Color(0.14, 0.07, 0.18, 0.98), Color(0.84, 0.56, 1.0, 1.0), 2, 4, 0, 0)
	_sb_glow_cyan = UiThemeFactory.make_box(Color(0.06, 0.15, 0.20, 0.98), Color(0.36, 0.92, 1.0, 1.0), 2, 4, 0, 0)
	_sb_glow_ember = UiThemeFactory.make_box(Color(0.18, 0.08, 0.04, 0.98), Color(1.0, 0.54, 0.18, 1.0), 2, 4, 0, 0)


func _style_progress_bar(bar: ProgressBar, fill_color: Color) -> void:
	if bar == null:
		return
	bar.modulate = Color.WHITE
	bar.add_theme_stylebox_override(&"fill", UiThemeFactory.make_box(fill_color, Color(1.0, 1.0, 1.0, 0.18), 0, 3, 0, 0))


func set_local_peer_id(peer_id: int) -> void:
	_local_peer_id = peer_id


func set_talent_ranks(ranks: Dictionary) -> void:
	_talent_ranks = ranks.duplicate()


func set_equip_bonus_damage(bonus_dmg: float) -> void:
	_equip_bonus_damage = bonus_dmg


func _cache_hotbar_nodes() -> void:
	_slot_panels.clear()
	_slot_icons.clear()
	_slot_keys.clear()
	_slot_costs.clear()
	_slot_cd_fills.clear()
	_slot_cd_labels.clear()

	for i: int in range(PlayerCombatState.SKILL_SLOT_COUNT):
		var slot_node: Panel = _hotbar_box.get_node_or_null("Slot%d" % i) as Panel
		if slot_node == null:
			continue
		slot_node.mouse_filter = Control.MOUSE_FILTER_PASS
		slot_node.add_theme_stylebox_override(&"panel", _sb_normal)
		var cap_slot: int = i
		slot_node.mouse_entered.connect(func() -> void:
			_hovered_slot_idx = cap_slot
			_on_skill_slot_hovered(cap_slot)
		)
		slot_node.mouse_exited.connect(func() -> void:
			if _hovered_slot_idx == cap_slot:
				_hovered_slot_idx = -1
			TooltipOverlay.hide_now()
		)

		var icon_rect: TextureRect = slot_node.get_node("IconRect") as TextureRect
		var k_lbl: Label = slot_node.get_node("KeyLabel") as Label
		var cost_lbl: Label = slot_node.get_node("CostLabel") as Label
		var cd_fill: ColorRect = slot_node.get_node("CooldownFill") as ColorRect
		var cd_lbl: Label = slot_node.get_node("CooldownLabel") as Label

		icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		k_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cost_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cd_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cd_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE

		UiThemeFactory.apply_bold_font(k_lbl, 9)
		UiThemeFactory.apply_hud_outline(k_lbl, 2)
		k_lbl.add_theme_color_override(&"font_color", UiThemeFactory.COL_GOLD)

		UiThemeFactory.apply_bold_font(cost_lbl, 10)
		UiThemeFactory.apply_hud_outline(cost_lbl, 2)

		UiThemeFactory.apply_bold_font(cd_lbl, 15)
		UiThemeFactory.apply_hud_outline(cd_lbl, 2)

		_slot_panels.append(slot_node)
		_slot_icons.append(icon_rect)
		_slot_keys.append(k_lbl)
		_slot_costs.append(cost_lbl)
		_slot_cd_fills.append(cd_fill)
		_slot_cd_labels.append(cd_lbl)


func _setup_potion_slot() -> void:
	if _potion_slot == null:
		return
	_potion_slot.mouse_filter = Control.MOUSE_FILTER_PASS
	_potion_slot.add_theme_stylebox_override(&"panel", _sb_normal)
	_potion_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	for c: Control in [_potion_icon, _potion_cd_fill, _potion_key_lbl, _potion_count_lbl, _potion_cd_lbl]:
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE

	UiThemeFactory.apply_bold_font(_potion_key_lbl, 9)
	UiThemeFactory.apply_hud_outline(_potion_key_lbl, 2)
	_potion_key_lbl.add_theme_color_override(&"font_color", UiThemeFactory.COL_GOLD)

	UiThemeFactory.apply_bold_font(_potion_count_lbl, 10)
	UiThemeFactory.apply_hud_outline(_potion_count_lbl, 2)

	UiThemeFactory.apply_bold_font(_potion_cd_lbl, 15)
	UiThemeFactory.apply_hud_outline(_potion_cd_lbl, 2)

	var pot_cfg: ItemConfig = ItemRegistry.get_item("health_potion")
	if pot_cfg != null and pot_cfg.icon != null:
		_potion_icon.texture = pot_cfg.icon

	_potion_slot.mouse_entered.connect(func() -> void:
		_hovered_potion_slot = true
		var cfg: ItemConfig = ItemRegistry.get_item("health_potion")
		if cfg != null:
			TooltipOverlay.show_item(cfg, null)
	)
	_potion_slot.mouse_exited.connect(func() -> void:
		_hovered_potion_slot = false
		TooltipOverlay.hide_now()
	)


func _on_skill_slot_hovered(slot_idx: int) -> void:
	if _class_config == null:
		return
	var skill: SkillConfig = _class_config.get_skill_in_slot(slot_idx)
	if skill == null:
		return
	var resolved: Dictionary = PlayerCombatState.compute_resolved_skill_stats(
		skill,
		_class_config.class_id,
		_talent_ranks,
		_equip_bonus_damage
	)
	TooltipOverlay.show_skill(skill, resolved, _class_config.uses_mana)


func set_class_config(cfg: ClassConfig) -> void:
	_class_config = cfg
	if _class_config == null:
		return

	_mana_bar.visible = _class_config.uses_mana
	var slot_count: int = mini(_slot_panels.size(), PlayerCombatState.SKILL_SLOT_COUNT)
	for i: int in range(slot_count):
		var skill: SkillConfig = _class_config.get_skill_in_slot(i)
		_slot_panels[i].visible = skill != null
		if skill == null:
			continue
		_slot_keys[i].text = skill.key_hint
		_slot_icons[i].texture = skill.icon
		var show_mp: bool = _class_config.uses_mana and skill.mana_cost > 0.0
		_slot_costs[i].visible = show_mp
		if show_mp:
			_slot_costs[i].text = "%d" % int(skill.mana_cost)


func apply_snapshot(snap: PlayerSnapshot) -> void:
	if not visible:
		return

	var cls_name: String = _class_config.display_name if _class_config != null else snap.class_id.capitalize()
	if snap.is_ghost:
		_header_label.text = "%s  [GHOST — Return to Corpse & Press E]" % cls_name
		_header_label.modulate = Color(0.58, 0.94, 1.0, 1.0)
	else:
		var combat_tag: String = "  [IN COMBAT]" if snap.in_combat else "  [Out of Combat]"
		var block_tag: String = "  [BLOCKING]" if snap.is_blocking else ""
		var chi_tag: String = "  [CHI +25%]" if snap.chi_empowered else ""
		var stealth_tag: String = "  [STEALTH]" if snap.is_stealthed else ""
		_header_label.text = "%s%s%s%s%s" % [cls_name, combat_tag, block_tag, chi_tag, stealth_tag]
		_header_label.modulate = Color(0.75, 0.64, 1.0, 1.0) if snap.is_stealthed else (Color(1.0, 0.56, 0.36, 1.0) if snap.in_combat else Color(0.75, 0.92, 0.82, 1.0))

	_hp_bar.max_value = maxf(1.0, snap.max_hp)
	_hp_bar.value = clampf(snap.hp, 0.0, snap.max_hp)
	var shield_int: int = int(roundf(snap.shield_hp))
	var shield_suffix: String = "  (+%d Shield)" % shield_int if shield_int > 0 else ""
	_hp_label.text = "HP: %d / %d%s" % [int(roundf(snap.hp)), int(roundf(snap.max_hp)), shield_suffix]

	if shield_int > 0:
		_shield_overlay.visible = true
		var ratio: float = clampf(snap.shield_hp / maxf(1.0, snap.max_hp), 0.0, 1.0)
		_shield_overlay.size.x = _hp_bar.size.x * ratio
	else:
		_shield_overlay.visible = false

	var uses_mana: bool = _class_config != null and _class_config.uses_mana
	_mana_bar.visible = uses_mana
	if uses_mana:
		_mana_bar.max_value = maxf(1.0, snap.max_mana)
		_mana_bar.value = clampf(snap.mana, 0.0, snap.max_mana)
		_mana_label.text = "Mana: %d / %d" % [int(roundf(snap.mana)), int(roundf(snap.max_mana))]

	if snap.xp_to_next > 0:
		_xp_bar.max_value = float(snap.xp_to_next)
		_xp_bar.value = clampf(float(snap.xp), 0.0, float(snap.xp_to_next))
		_xp_label.text = "Lv %d  XP: %d / %d" % [snap.level, snap.xp, snap.xp_to_next]
	else:
		_xp_bar.max_value = 1.0
		_xp_bar.value = 1.0
		_xp_label.text = "Lv %d  MAX LEVEL" % snap.level

	_gold_label.text = "%dg" % snap.gold

	_cast_bar.visible = snap.cast_progress > 0.001
	_cast_bar.value = snap.cast_progress * 100.0
	if _cast_label != null:
		_cast_label.text = snap.channel_label

	var is_casting_pyro: bool = snap.cast_progress > 0.001 and snap.channel_label.contains("Pyroclasm")

	# Update 48x48 Skill Icon Slots
	for i: int in range(mini(PlayerCombatState.SKILL_SLOT_COUNT, _slot_panels.size())):
		if not _slot_panels[i].visible:
			continue
		var skill: SkillConfig = _class_config.get_skill_in_slot(i) if _class_config != null else null
		var rem: float = float(snap.skill_cooldowns[i]) if i < snap.skill_cooldowns.size() else 0.0
		var total: float = skill.cooldown if skill != null else 1.0
		if skill != null:
			var resolved: Dictionary = PlayerCombatState.compute_resolved_skill_stats(skill, _class_config.class_id, _talent_ranks, _equip_bonus_damage)
			total = maxf(0.15, float(resolved.get("cooldown", total)))

		var on_cd: bool = rem > 0.02
		var ratio: float = clampf(rem / maxf(0.01, total), 0.0, 1.0)
		_slot_cd_fills[i].visible = on_cd
		_slot_cd_fills[i].size.y = SLOT_SIZE_PX * ratio
		_slot_cd_fills[i].position.y = SLOT_SIZE_PX - _slot_cd_fills[i].size.y
		_slot_cd_labels[i].visible = rem > 0.05
		_slot_cd_labels[i].text = "%.1f" % rem

		var is_oom: bool = uses_mana and skill != null and skill.mana_cost > 0.0 and snap.mana < skill.mana_cost
		if _slot_costs[i].visible:
			_slot_costs[i].add_theme_color_override(
				&"font_color",
				UiThemeFactory.COL_DANGER if is_oom else Color(0.38, 0.88, 1.0, 1.0)
			)

		# Dim icon when on cooldown, OOM, or Ghost
		if snap.is_ghost or on_cd or is_oom:
			_slot_icons[i].modulate = Color(0.42, 0.45, 0.54, 0.85)
		else:
			_slot_icons[i].modulate = Color.WHITE

		# Contextual border glow priority: Empowered/Active > Hover > Normal
		var glow_sb: StyleBoxFlat = _resolve_slot_glow(skill, snap, is_casting_pyro)
		if glow_sb != null:
			_slot_panels[i].add_theme_stylebox_override(&"panel", glow_sb)
		elif _hovered_slot_idx == i:
			_slot_panels[i].add_theme_stylebox_override(&"panel", _sb_hover)
		else:
			_slot_panels[i].add_theme_stylebox_override(&"panel", _sb_normal)

	# Update dedicated 48x48 [Q] Health Potion Slot
	if _potion_slot != null:
		var pot_on_cd: bool = snap.potion_cooldown > 0.02
		var pot_ratio: float = clampf(snap.potion_cooldown / PlayerCombatState.POTION_COOLDOWN_SEC, 0.0, 1.0)
		_potion_cd_fill.visible = pot_on_cd
		_potion_cd_fill.size.y = SLOT_SIZE_PX * pot_ratio
		_potion_cd_fill.position.y = SLOT_SIZE_PX - _potion_cd_fill.size.y
		_potion_cd_lbl.visible = snap.potion_cooldown > 0.05
		_potion_cd_lbl.text = "%.1f" % snap.potion_cooldown
		_potion_count_lbl.text = "x%d" % snap.potion_count
		_potion_count_lbl.add_theme_color_override(
			&"font_color",
			UiThemeFactory.COL_DANGER if snap.potion_count <= 0 else UiThemeFactory.COL_EMERALD
		)
		_potion_icon.modulate = Color(0.42, 0.45, 0.54, 0.82) if (snap.is_ghost or pot_on_cd or snap.potion_count <= 0) else Color.WHITE
		_potion_slot.add_theme_stylebox_override(&"panel", _sb_hover if _hovered_potion_slot else _sb_normal)

	_refresh_status_row(_player_status_row, snap.statuses, true)


func _resolve_slot_glow(skill: SkillConfig, snap: PlayerSnapshot, is_casting_pyro: bool) -> StyleBoxFlat:
	if skill == null or snap.is_ghost:
		return null
	var sid: String = skill.skill_id
	# Monk Chi Empowerment -> golden glow on Spirit Barrier & Mending Pulse
	if snap.chi_empowered and (sid == "monk_spirit_barrier" or sid == "monk_mending_pulse"):
		return _sb_glow_gold
	# Bandit Vanish -> violet-gold glow on melee openers
	if snap.is_stealthed and (sid == "bandit_twin_daggers" or sid == "bandit_serrated_cut" or sid == "bandit_shadow_lunge"):
		return _sb_glow_violet
	# Knight Shield Block -> cyan glow while actively guarding
	if snap.is_blocking and sid == "knight_block":
		return _sb_glow_cyan
	# Wizard Pyroclasm -> ember-orange glow during its 0.40s cast windup
	if is_casting_pyro and sid == "wizard_pyroclasm":
		return _sb_glow_ember
	return null


func apply_boss_snapshot(boss_snap: EnemySnapshot) -> void:
	if _boss_container == null:
		return
	if not visible or boss_snap == null or boss_snap.hp <= 0.0:
		_boss_container.visible = false
		return

	_boss_container.visible = true
	var phase_label: String = "Phase 2 (Enraged)" if boss_snap.boss_phase >= 2 else "Phase 1"
	var display_name: String = "Stoneback Matriarch" if boss_snap.mob_id == "stoneback_matriarch" else boss_snap.mob_id.capitalize()
	_boss_title_label.text = "%s — %s" % [display_name, phase_label]
	_boss_title_label.modulate = Color(1.0, 0.45, 0.95, 1.0) if boss_snap.boss_phase >= 2 else Color(0.95, 0.78, 1.0, 1.0)

	_boss_hp_bar.max_value = maxf(1.0, boss_snap.max_hp)
	_boss_hp_bar.value = clampf(boss_snap.hp, 0.0, boss_snap.max_hp)
	var pct: int = int(roundf(100.0 * clampf(boss_snap.hp / maxf(1.0, boss_snap.max_hp), 0.0, 1.0)))
	_boss_hp_label.text = "%d / %d (%d%%)" % [int(roundf(boss_snap.hp)), int(roundf(boss_snap.max_hp)), pct]

	if _boss_aggro_label != null:
		if boss_snap.target_peer_id > 0:
			var is_me: bool = _local_peer_id > 0 and boss_snap.target_peer_id == _local_peer_id
			var who: String = "YOU" if is_me else "P%d" % boss_snap.target_peer_id
			var tnt_suffix: String = " [TAUNTED %.1fs]" % boss_snap.taunt_remaining if boss_snap.taunt_remaining > 0.05 else ""
			_boss_aggro_label.text = "Aggro: %s%s" % [who, tnt_suffix]
			_boss_aggro_label.modulate = Color(1.0, 0.82, 0.25, 1.0) if is_me else Color(0.45, 0.88, 1.0, 1.0)
		else:
			_boss_aggro_label.text = "Aggro: Unengaged"
			_boss_aggro_label.modulate = Color(0.7, 0.74, 0.82, 1.0)

	_refresh_status_row(_boss_status_row, boss_snap.statuses, false)

	if boss_snap.ai_state == EnemyController.AIState.WINDUP and boss_snap.telegraph_kind == 3:
		_boss_alert_label.text = "CAVERN TREMOR INCOMING! (Shield / Heal!)"
		_boss_alert_label.modulate = Color(1.0, 0.42, 0.96, 1.0)
		_boss_alert_label.visible = true
	elif boss_snap.ai_state == EnemyController.AIState.WINDUP and boss_snap.telegraph_kind == 4:
		_boss_alert_label.text = "PHASE 2 TRANSITION — ADD SPAWNING!"
		_boss_alert_label.modulate = Color(0.92, 0.56, 1.0, 1.0)
		_boss_alert_label.visible = true
	elif boss_snap.ai_state == EnemyController.AIState.WINDUP and boss_snap.telegraph_kind == 2:
		_boss_alert_label.text = "CRUSHING CHARGE — BLOCK / DODGE!"
		_boss_alert_label.modulate = Color(1.0, 0.52, 0.32, 1.0)
		_boss_alert_label.visible = true
	elif boss_snap.ai_state == EnemyController.AIState.EVADE_RESET:
		_boss_alert_label.text = "BOSS EVADING / RESETTING"
		_boss_alert_label.modulate = Color(0.8, 0.86, 1.0, 1.0)
		_boss_alert_label.visible = true
	else:
		_boss_alert_label.visible = false


func _refresh_status_row(row: HBoxContainer, statuses: Array, is_player_row: bool) -> void:
	if row == null:
		return
	var sig_parts: Array[String] = []
	for s_val: Variant in statuses:
		var arr: Array = s_val as Array
		if arr.size() >= 4:
			sig_parts.append("%s:%.1f:%d" % [str(arr[0]), snappedf(float(arr[1]), 0.1), int(arr[3])])
	var sig: String = "|".join(sig_parts)
	if is_player_row:
		if sig == _last_player_status_sig:
			return
		_last_player_status_sig = sig
	else:
		if sig == _last_boss_status_sig:
			return
		_last_boss_status_sig = sig

	if _hovering_status_tooltip:
		_hovering_status_tooltip = false
		TooltipOverlay.hide_now()

	for child: Node in row.get_children():
		child.queue_free()

	row.visible = not statuses.is_empty()
	for s_val: Variant in statuses:
		var arr: Array = s_val as Array
		if arr.size() < 4:
			continue
		var eid: String = str(arr[0])
		var rem: float = float(arr[1])
		var stacks: int = int(arr[3])
		var cfg: StatusEffectConfig = StatusEffectRegistry.get_effect(eid)
		var code: String = cfg.badge_code if cfg != null else eid.left(3).to_upper()
		var col: Color = cfg.badge_color if cfg != null else Color(0.82, 0.86, 0.95, 1.0)
		var pill: Label = Label.new()
		pill.mouse_filter = Control.MOUSE_FILTER_PASS
		pill.add_theme_font_size_override(&"font_size", 10)
		pill.modulate = col
		var stack_str: String = "x%d " % stacks if stacks > 1 else ""
		pill.text = "[%s %s%.1fs]" % [code, stack_str, maxf(0.0, rem)]
		if cfg != null:
			var cap_cfg: StatusEffectConfig = cfg
			var cap_rem: float = rem
			var cap_st: int = stacks
			pill.mouse_entered.connect(func() -> void:
				_hovering_status_tooltip = true
				TooltipOverlay.show_status(cap_cfg, cap_rem, cap_st)
			)
			pill.mouse_exited.connect(func() -> void:
				_hovering_status_tooltip = false
				TooltipOverlay.hide_now()
			)
		row.add_child(pill)

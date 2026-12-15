class_name CombatHud
extends CanvasLayer
## Client-only compact combat HUD (Slice 0.4b).
## Displays HP bar + Spirit Barrier shield overlay, Mana bar (hidden for Knight),
## XP bar, unified Cast / Gather channel bar, quick Potion [Q], and panel shortcuts (I/M/C/T).

signal toggle_inventory_requested()
signal toggle_map_requested()
signal toggle_crafting_requested()
signal toggle_talents_requested()

var _class_config: ClassConfig = null

@onready var _boss_container: Control = $TopCenterBoss
@onready var _boss_title_label: Label = $TopCenterBoss/BossPanel/VBox/BossTitleLabel
@onready var _boss_hp_bar: ProgressBar = $TopCenterBoss/BossPanel/VBox/BossHpBar
@onready var _boss_hp_label: Label = $TopCenterBoss/BossPanel/VBox/BossHpBar/BossHpLabel
@onready var _boss_alert_label: Label = $TopCenterBoss/BossPanel/VBox/BossAlertLabel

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
@onready var _potion_label: Label = $BottomCenter/Panel/VBox/UtilityRow/PotionLabel
@onready var _gold_label: Label = $BottomCenter/Panel/VBox/UtilityRow/GoldLabel
@onready var _map_button: Button = $BottomCenter/Panel/VBox/UtilityRow/MapButton
@onready var _craft_button: Button = $BottomCenter/Panel/VBox/UtilityRow/CraftButton
@onready var _talent_button: Button = $BottomCenter/Panel/VBox/UtilityRow/TalentButton
@onready var _bag_button: Button = $BottomCenter/Panel/VBox/UtilityRow/BagButton

var _slot_names: Array[Label] = []
var _slot_keys: Array[Label] = []
var _slot_cd_fills: Array[ColorRect] = []
var _slot_cd_labels: Array[Label] = []


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		visible = false
		return

	visible = false
	_boss_container.visible = false
	_boss_alert_label.visible = false
	_cast_bar.visible = false
	_shield_overlay.visible = false
	for btn: Button in [_map_button, _craft_button, _talent_button, _bag_button]:
		btn.focus_mode = Control.FOCUS_NONE
	_map_button.pressed.connect(func() -> void: _map_button.release_focus(); toggle_map_requested.emit())
	_craft_button.pressed.connect(func() -> void: _craft_button.release_focus(); toggle_crafting_requested.emit())
	_talent_button.pressed.connect(func() -> void: _talent_button.release_focus(); toggle_talents_requested.emit())
	_bag_button.pressed.connect(func() -> void: _bag_button.release_focus(); toggle_inventory_requested.emit())
	_cache_hotbar_nodes()


func _cache_hotbar_nodes() -> void:
	_slot_names.clear()
	_slot_keys.clear()
	_slot_cd_fills.clear()
	_slot_cd_labels.clear()

	for child: Node in _hotbar_box.get_children():
		_slot_keys.append(child.get_node("KeyLabel") as Label)
		_slot_names.append(child.get_node("NameLabel") as Label)
		_slot_cd_fills.append(child.get_node("CooldownFill") as ColorRect)
		_slot_cd_labels.append(child.get_node("CooldownLabel") as Label)


func set_class_config(cfg: ClassConfig) -> void:
	_class_config = cfg
	if _class_config == null:
		return

	_mana_bar.visible = _class_config.uses_mana
	for i: int in range(mini(4, _slot_names.size())):
		var skill: SkillConfig = _class_config.get_skill_in_slot(i)
		if skill == null:
			continue
		_slot_keys[i].text = skill.key_hint
		var mp_suffix: String = "\n(%d MP)" % int(skill.mana_cost) if (_class_config.uses_mana and skill.mana_cost > 0.0) else ""
		_slot_names[i].text = "%s%s" % [skill.display_name, mp_suffix]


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
		_header_label.text = "%s%s%s%s" % [cls_name, combat_tag, block_tag, chi_tag]
		_header_label.modulate = Color(1.0, 0.56, 0.36, 1.0) if snap.in_combat else Color(0.75, 0.92, 0.82, 1.0)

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

	var pot_cd_str: String = " (%.1fs)" % snap.potion_cooldown if snap.potion_cooldown > 0.05 else ""
	_potion_label.text = "[Q] Pot x%d%s" % [snap.potion_count, pot_cd_str]
	_potion_label.modulate = Color(0.65, 0.65, 0.72, 1.0) if (snap.potion_count <= 0 or snap.potion_cooldown > 0.05) else Color(0.45, 0.96, 0.56, 1.0)
	_gold_label.text = "%dg" % snap.gold

	_cast_bar.visible = snap.cast_progress > 0.001
	_cast_bar.value = snap.cast_progress * 100.0
	if _cast_label != null:
		_cast_label.text = snap.channel_label

	for i: int in range(mini(4, _slot_cd_fills.size())):
		var rem: float = float(snap.skill_cooldowns[i]) if i < snap.skill_cooldowns.size() else 0.0
		var skill: SkillConfig = _class_config.get_skill_in_slot(i) if _class_config != null else null
		var total: float = skill.cooldown if skill != null else 1.0
		var ratio: float = clampf(rem / maxf(0.01, total), 0.0, 1.0)
		_slot_cd_fills[i].visible = rem > 0.02
		_slot_cd_fills[i].size.y = 54.0 * ratio
		_slot_cd_fills[i].position.y = 54.0 - _slot_cd_fills[i].size.y
		_slot_cd_labels[i].visible = rem > 0.05
		_slot_cd_labels[i].text = "%.1f" % rem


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

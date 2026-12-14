class_name CombatHud
extends CanvasLayer
## Client-only compact combat HUD (Slice 0.3).
## Displays HP bar, Mana bar (hidden for Knight), combat indicator, mobile cast bar,
## and 4-slot skill hotbar (LMB, RMB, 1, 2) with live cooldown sweeps.

var _class_config: ClassConfig = null

@onready var _header_label: Label = $BottomCenter/Panel/VBox/HeaderLabel
@onready var _hp_bar: ProgressBar = $BottomCenter/Panel/VBox/HpBar
@onready var _hp_label: Label = $BottomCenter/Panel/VBox/HpBar/HpLabel
@onready var _mana_bar: ProgressBar = $BottomCenter/Panel/VBox/ManaBar
@onready var _mana_label: Label = $BottomCenter/Panel/VBox/ManaBar/ManaLabel
@onready var _cast_bar: ProgressBar = $BottomCenter/Panel/VBox/CastBar
@onready var _hotbar_box: HBoxContainer = $BottomCenter/Panel/VBox/Hotbar

var _slot_names: Array[Label] = []
var _slot_keys: Array[Label] = []
var _slot_cd_fills: Array[ColorRect] = []
var _slot_cd_labels: Array[Label] = []


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		visible = false
		return

	visible = false
	_cast_bar.visible = false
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
	var combat_tag: String = "  [IN COMBAT]" if snap.in_combat else "  [Out of Combat]"
	var block_tag: String = "  [BLOCKING]" if snap.is_blocking else ""
	_header_label.text = "%s%s%s" % [cls_name, combat_tag, block_tag]
	_header_label.modulate = Color(1.0, 0.56, 0.36, 1.0) if snap.in_combat else Color(0.75, 0.92, 0.82, 1.0)

	_hp_bar.max_value = maxf(1.0, snap.max_hp)
	_hp_bar.value = clampf(snap.hp, 0.0, snap.max_hp)
	_hp_label.text = "HP: %d / %d" % [int(roundf(snap.hp)), int(roundf(snap.max_hp))]

	var uses_mana: bool = _class_config != null and _class_config.uses_mana
	_mana_bar.visible = uses_mana
	if uses_mana:
		_mana_bar.max_value = maxf(1.0, snap.max_mana)
		_mana_bar.value = clampf(snap.mana, 0.0, snap.max_mana)
		_mana_label.text = "Mana: %d / %d" % [int(roundf(snap.mana)), int(roundf(snap.max_mana))]

	_cast_bar.visible = snap.cast_progress > 0.001
	_cast_bar.value = snap.cast_progress * 100.0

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

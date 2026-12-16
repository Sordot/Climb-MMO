class_name ClassConfig
extends Resource
## Data-driven class definition (Phase 0 / Slice 0.3: Knight and Wizard).

@export var class_id: String = "knight"
@export var display_name: String = "Knight"
@export var uses_mana: bool = false
## Baseline threat multiplier for damage dealt (e.g. Knight = 1.6x tank threat).
@export var threat_multiplier: float = 1.0

@export_group("Base Vitals & Scaling")
@export var base_max_hp: float = 140.0
@export var hp_per_level: float = 16.0
@export var base_max_mana: float = 0.0
@export var mana_per_level: float = 0.0

@export_group("Sustain & Combat Timer")
@export var combat_timeout_sec: float = 5.0
@export var ooc_hp_regen_per_sec: float = 16.0
@export var ooc_mana_regen_per_sec: float = 20.0
@export var in_combat_mana_regen_per_sec: float = 1.5

@export_group("Kit & Movement")
@export var movement_config: MovementConfig
@export var skills: Array[SkillConfig] = []
@export var accent_color: Color = Color(0.85, 0.72, 0.35, 1.0)


func get_max_hp_for_level(level: int) -> float:
	return base_max_hp + float(maxi(0, level - 1)) * hp_per_level


func get_max_mana_for_level(level: int) -> float:
	if not uses_mana:
		return 0.0
	return base_max_mana + float(maxi(0, level - 1)) * mana_per_level


func get_skill_in_slot(slot_index: int) -> SkillConfig:
	for skill: SkillConfig in skills:
		if skill != null and skill.slot_index == slot_index:
			return skill
	if slot_index >= 0 and slot_index < skills.size():
		return skills[slot_index]
	return null

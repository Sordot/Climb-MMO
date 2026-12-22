class_name StatusEffectConfig
extends Resource
## Data-driven status effect definition (Slice 0.6a).
## Shared across PlayerCombatState and EnemyController / BossController via StatusEffectContainer.

enum Category {
	BUFF,
	DEBUFF,
	DOT,
	HOT,
	STEALTH,
}

enum StackPolicy {
	REFRESH,
	STACK_INTENSITY,
	KEEP_HIGHEST,
}

@export var effect_id: String = ""
@export var display_name: String = ""
@export var category: Category = Category.DEBUFF

@export_group("Timing & Ticks")
@export var duration_sec: float = 5.0
## Multiplier applied to duration when affecting a Boss (e.g. 0.45 for roots).
@export var boss_duration_multiplier: float = 1.0
@export var tick_interval_sec: float = 0.0
@export var tick_damage: float = 0.0
@export var tick_heal: float = 0.0

@export_group("Modifiers & Flags")
@export var move_speed_multiplier: float = 1.0
## Multiplier to incoming damage (e.g. 1.20 = +20% Armor Shred / Vulnerability). Non-stacking across players.
@export var damage_taken_multiplier: float = 1.0
@export var is_root: bool = false
@export var is_stealth: bool = false
## Bonus damage multiplier fraction on opening attack breaking stealth (e.g. 0.50 = +50% Ambush).
@export var stealth_opener_bonus_pct: float = 0.0

@export_group("Maintenance Kit Buffs")
@export var is_maintenance_kit: bool = false
@export var bonus_melee_damage: float = 0.0
@export var bonus_ranged_damage: float = 0.0
@export var bonus_spell_heal_power: float = 0.0
@export var bonus_defense: float = 0.0
@export var bonus_max_hp: float = 0.0
@export var bonus_max_mana: float = 0.0

@export_group("Well-Fed & Triage Effects")
@export var is_well_fed: bool = false
@export var bonus_ooc_hp_regen: float = 0.0
@export var bonus_all_damage: float = 0.0
@export var is_triage_hot: bool = false

@export_group("Stacking & Greybox Badge")
@export var stack_policy: StackPolicy = StackPolicy.REFRESH
@export var max_stacks: int = 1
@export var badge_code: String = "FX"
@export var badge_color: Color = Color(0.8, 0.85, 0.95, 1.0)

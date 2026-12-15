class_name TalentConfig
extends Resource
## Data-driven specialization talent node (Phase 0 / Slice 0.4b).
## Supports 3 specialization trees per class; modifiers apply inside PlayerCombatState.resolve_skill_stats().

@export var talent_id: String = ""
@export var class_id: String = "knight"
@export_range(0, 2) var tree_index: int = 0
@export var tree_name: String = "Vanguard"
@export var display_name: String = ""
@export var description: String = ""
@export var max_rank: int = 2
## Skill ID modified by this talent (empty = applies to all skills of this class).
@export var target_skill_id: String = ""

@export_group("Per-Rank Modifiers")
@export var damage_pct_per_rank: float = 0.0
@export var cooldown_flat_per_rank: float = 0.0
@export var shield_pct_per_rank: float = 0.0
@export var heal_pct_per_rank: float = 0.0
@export var mana_refund_flat_per_rank: float = 0.0

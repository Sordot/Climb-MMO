class_name SkillConfig
extends Resource
## Data-driven skill definition (Phase 0 / Slice 0.3–0.4b).
## Base values live here; equipment and talent modifiers resolve cleanly in PlayerCombatState.

enum DeliveryType {
	MELEE_ARC,
	SELF_BUFF_BLOCK,
	DASH_MELEE,
	PROJECTILE,
	TELEPORT_BLINK,
	GROUND_AOE,
	SHIELD_ALLY,
	HEAL_PULSE,
	TAUNT_AOE,
	SELF_STATUS,
	DISENGAGE_VAULT,
	PLACE_TRAP,
	HOT_ALLY,
	SOUL_SIPHON,
}

enum AimMode {
	FACING_OR_CURSOR_X,
	CURSOR_DIRECTION,
}

@export var skill_id: String = ""
@export var display_name: String = ""
@export var key_hint: String = "LMB"
@export var slot_index: int = 0
@export var delivery_type: DeliveryType = DeliveryType.MELEE_ARC
@export var aim_mode: AimMode = AimMode.FACING_OR_CURSOR_X
@export var can_use_midair: bool = true

@export_group("Costs & Timing")
@export var mana_cost: float = 0.0
@export var cooldown: float = 0.5
## Brief cast/windup time before effect executes (player stays mobile while casting).
@export var windup_duration: float = 0.0
@export var active_duration: float = 0.14
## Post-swing recovery window (cancellable by skills with can_cancel_recovery or Dodge Roll).
@export var recovery_duration: float = 0.0
## Defensive cancel hooks (e.g., Shield Block / Arcane Blink).
@export var can_cancel_recovery: bool = false
@export var can_cancel_cast: bool = false

@export_group("Fairness & Impact Weight")
## Grants enemy contact/bump immunity during active_duration + bump_immunity_linger_sec.
@export var grants_bump_immunity: bool = false
@export var bump_immunity_linger_sec: float = 0.0
## Marks heavy skills for client-side hitstop, camera punch, heavy floating numbers, and crunch SFX.
@export var is_heavy_hit: bool = false

@export_group("Damage & Control")
@export var base_damage: float = 20.0
@export var knockback: Vector2 = Vector2(140.0, -70.0)
## Duration the enemy pauses chasing while knocked back (hitstun window).
@export var knockback_hitstun_sec: float = 0.22
@export var stagger_duration: float = 0.0
@export var slow_multiplier: float = 1.0
@export var slow_duration: float = 0.0
## Mana refunded strictly on hitting a valid enemy (Monk Palm Strike).
@export var mana_refund_on_hit: float = 0.0
## Grants Chi Empowerment (+25% next Spirit Barrier / Mending Pulse) strictly on valid enemy hit.
@export var grants_chi_empowerment: bool = false
@export var threat_multiplier: float = 1.0
@export var taunt_duration: float = 0.0
@export var backstab_bonus_pct: float = 0.0
@export var bleed_bonus_pct: float = 0.0
## Unified StatusEffectConfig IDs applied on hit / cast / trigger.
@export var applies_status_ids: Array[String] = []

@export_group("Traps & Deployables")
@export var trap_kind: String = ""
@export var trap_arm_sec: float = 0.5
@export var trap_lifetime_sec: float = 18.0
@export var trap_radius: float = 24.0
@export var trap_tick_interval_sec: float = 0.0
@export var trap_tick_damage: float = 0.0

@export_group("Healing & Shields")
@export var shield_amount: float = 0.0
@export var shield_duration: float = 5.0
@export var heal_amount: float = 0.0
@export var ally_range: float = 220.0

@export_group("Geometry & Delivery")
@export var hitbox_size: Vector2 = Vector2(52.0, 44.0)
@export var hitbox_offset: Vector2 = Vector2(30.0, -24.0)
@export var projectile_speed: float = 480.0
@export var projectile_range: float = 420.0
@export var projectile_radius: float = 7.0
@export var splash_radius: float = 0.0
@export var blink_distance: float = 160.0
@export var dash_impulse: Vector2 = Vector2(420.0, -40.0)
@export var aoe_radius: float = 96.0
@export var block_damage_reduction: float = 0.90

@export_group("Greybox Visuals")
@export var icon: Texture2D
@export var tint_color: Color = Color(0.95, 0.85, 0.45, 0.85)
@export var sfx_override: String = ""

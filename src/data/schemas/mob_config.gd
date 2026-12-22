class_name MobConfig
extends Resource
## Data-driven enemy definition (Phase 0 / Slice 0.3: Cave Spider & Tunnel Boar).

enum MovementMode {
	GROUNDED,
	FLYING,
}

enum MobAttackType {
	LOW_GROUND_SHOCKWAVE,
	TELEGRAPHED_CHARGE,
	FLYING_SWOOP,
	VENOM_TAIL_STING,
	COIL_LEAP_STRIKE,
	SPORE_CLOUD_BURST,
	DUAL_GROUND_POUND,
}

@export var mob_id: String = "cave_spider"
@export var display_name: String = "Cave Spider"
@export var level: int = 1
@export var max_hp: float = 85.0

@export_group("Physics & Body")
@export var movement_mode: MovementMode = MovementMode.GROUNDED
@export var collider_size: Vector2 = Vector2(32.0, 22.0)
@export var patrol_speed: float = 55.0
@export var chase_speed: float = 115.0
@export var jump_velocity: float = -520.0
@export var climb_speed: float = 115.0
@export var gravity: float = 1350.0
@export var max_fall_speed: float = 650.0

@export_group("Aggro, Anti-Cheese & Respawn")
@export var aggro_range: float = 280.0
@export var leash_range: float = 520.0
@export var patrol_radius: float = 96.0
@export var can_climb_ladders: bool = false
@export var can_jump_chase: bool = false
@export var can_platform_leap: bool = false
@export var platform_leap_max_height: float = 160.0
@export var platform_leap_max_horiz: float = 240.0
@export var platform_leap_coil_sec: float = 0.24
@export var platform_leap_cooldown_sec: float = 1.65
@export var evade_unreachable_timeout: float = 3.0
@export var evade_perch_timeout: float = 1.8
@export var respawn_time_sec: float = 10.0

@export_group("Anti-Perch Ranged Fallback")
@export var anti_perch_enabled: bool = false
@export var anti_perch_range: float = 340.0
@export var anti_perch_max_height: float = 230.0
@export var anti_perch_grace_sec: float = 1.25
@export var anti_perch_damage: float = 15.0
@export var anti_perch_projectile_speed: float = 310.0
@export var anti_perch_windup_sec: float = 0.65
@export var anti_perch_cooldown_sec: float = 2.6

@export_group("Contact Bump Damage")
@export var bump_damage: float = 6.0
@export var bump_knockback: Vector2 = Vector2(160.0, -90.0)
@export var bump_grace_sec: float = 0.85

@export_group("Primary Telegraphed Attack")
@export var attack_type: MobAttackType = MobAttackType.LOW_GROUND_SHOCKWAVE
@export var attack_range: float = 210.0
@export var attack_windup_sec: float = 0.55
@export var attack_active_sec: float = 0.25
@export var attack_recovery_sec: float = 0.45
@export var attack_cooldown_sec: float = 2.0
@export var attack_damage: float = 18.0
@export var attack_knockback: Vector2 = Vector2(200.0, -110.0)
@export var attack_speed: float = 290.0
@export var attack_hitbox_size: Vector2 = Vector2(26.0, 14.0)
@export var attack_range_travel: float = 260.0
@export var attack_applies_status_id: String = ""

@export_group("Flying Movement & Swoop")
@export var hover_bob_amplitude: float = 8.0
@export var hover_bob_speed: float = 2.8
@export var roost_preferred_height_above_target: float = 88.0
@export var swoop_arc_depth: float = 26.0
@export var fly_max_above_home: float = 140.0
@export var fly_max_below_home: float = 220.0

@export_group("Boss Encounter")
@export var is_boss: bool = false
@export var phase_2_hp_ratio: float = 0.5
@export var shockwave_damage: float = 24.0
@export var shockwave_speed: float = 290.0
@export var tremor_damage: float = 24.0
@export var tremor_windup_sec: float = 1.2
@export var phase_2_add_mob: MobConfig

@export_group("Rewards & Loot")
@export var xp_reward: int = 35
@export var gold_min: int = 1
@export var gold_max: int = 2
## Single weighted gear-roll gate for regular mobs (Slice 0.19): when > 0.0, all non-Epic
## equippable loot_table entries share ONE per-kill gear roll of `gear_drop_chance`, weighted
## by each entry's `drop_chance` so expanding item variety never inflates drop frequency.
@export var gear_drop_chance: float = 0.0
@export var loot_table: Array[LootDropEntry] = []

@export_group("Corpse Skinning")
@export var is_skinnable: bool = false
@export var skin_yield_item_id: String = ""
@export var skin_req_level: int = 1
## Minimum passive skinning knife tier required in bag (0 = Worn Knife, 1 = Iron Knife, 2 = Obsidian Knife).
@export var skin_required_tool_tier: int = 0
@export var skin_prof_xp: int = 24
@export var skin_char_xp: int = 12

@export_group("Greybox Visuals")
@export var body_color: Color = Color(0.45, 0.28, 0.54, 1.0)
@export var telegraph_color: Color = Color(0.98, 0.58, 0.16, 1.0)

@export_group("Pixel-Art Visuals")
## Exported Aseprite horizontal PNG sheet (sibling .json resolved via AsepriteFramesCache).
## Leave empty for greybox fallback.
@export var sprite_sheet_path: String = ""
## Optional frame-synced unshaded emissive overlay sheet (glowing eyes / boss obsidian veins).
@export var emissive_sheet_path: String = ""
## Optional tint applied to the enemy body sprite (preserves hit-flash, SLOW, STAGGER, and EVADE tints).
@export var sprite_tint: Color = Color.WHITE
## Offset from feet (0, 0) so bottom of sprite frame sits flush on floor y = 0.
@export var sprite_offset: Vector2 = Vector2(0.0, -16.0)

class_name PlayerCombatState
extends RefCounted
## Server-authoritative player combat state (HP, Mana, Shield absorb, Chi Empowerment,
## cooldowns, Shield Block, mobile cast windups, gathering channels, talent modifiers,
## equipment stats, combat timer, passive OOC regen, and per-mob bump grace timers).

const SKILL_SLOT_COUNT: int = 5
const POTION_COOLDOWN_SEC: float = 3.0
const TRIAGE_COOLDOWN_SEC: float = 6.0
const GADGET_COOLDOWN_SEC: float = 12.0
const PRISM_FLARE_DAMAGE_MULT: float = 1.05
const CHI_EMPOWER_DURATION_SEC: float = 8.0
const CHI_EMPOWER_MULTIPLIER: float = 1.25
const CAST_CANCEL_LOCKOUT_SEC: float = 0.50
const MELEE_COMBO_RESET_SEC: float = 1.05
const SKIN_CHANNEL_DURATION_SEC: float = 1.8
const FISHING_WAIT_MIN_SEC: float = 2.0
const FISHING_WAIT_MAX_SEC: float = 4.5
const FISHING_BITE_WINDOW_SEC: float = 1.6
const FISHING_REEL_BURST_SEC: float = 0.42

enum FishingPhase {
	NONE,
	WAITING,
	BITE,
}

## Replicated 4-bit activity kind packed into PlayerSnapshot.flags bits 8..11 (Slice 0.24).
enum ActivityKind {
	NONE = 0,
	MINING = 1,
	LOGGING = 2,
	BOTANY = 3,
	SKINNING = 4,
	FISHING_WAIT = 5,
	FISHING_REEL = 6,
	CRAFT_SMITH = 7,
	CRAFT_COOK = 8,
	CRAFT_ALCHEMY = 9,
	CRAFT_GENERAL = 10,
}

var class_config: ClassConfig = null
var race_id: String = "human"
var level: int = 1
var hp: float = 140.0
var max_hp: float = 140.0
var mana: float = 0.0
var max_mana: float = 0.0
var combat_timer: float = 0.0
var potion_cooldown: float = 0.0
var triage_cooldown: float = 0.0
var gadget_cooldown: float = 0.0
## Strictly non-stacking +5% damage aura while standing inside any ally's Prism Signal Flare (160 px).
var prism_flare_aura_active: bool = false
## Server-validated dev God Mode: clamps HP >= 1 so damage, shield absorb, and Monk heals stay testable.
var god_mode: bool = false

# Proactive Damage-Absorbing Shield (Monk Spirit Barrier — non-stacking max() refresh).
var shield_hp: float = 0.0
var shield_timer: float = 0.0

# Monk Chi Empowerment (+25% next Spirit Barrier / Mending Pulse, granted only on enemy hit).
var chi_empowered_timer: float = 0.0

var equip_bonus_hp: float = 0.0
var equip_bonus_damage: float = 0.0
var equip_bonus_defense: float = 0.0
var equipped_weapon: ItemConfig = null
var equipped_offhand_weapon: ItemConfig = null
var talent_ranks: Dictionary = {}

# Deterministic 2-piece melee basic attack combo state (0 <-> 1, resets after 1.05s inactivity).
var melee_combo_step: int = 0
var melee_combo_reset_timer: float = 0.0

var cooldowns: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0]

# Unified data-driven status effects (HoTs, Stealth, buffs/debuffs).
var status_effects: StatusEffectContainer = StatusEffectContainer.new()

# Timed active directional Shield Block (Knight RMB)
var block_timer: float = 0.0
var block_facing: int = 1
var block_damage_reduction: float = 0.90

# Data-driven bump immunity (e.g., Vanguard Lunge, Shield Block, Arcane Blink) & attack recovery
var bump_immunity_timer: float = 0.0
var attack_recovery_timer: float = 0.0

# Mobile cast windup (e.g., Wizard Pyroclasm 0.40s — player keeps moving/jumping!)
var casting_skill: SkillConfig = null
var cast_slot_index: int = -1
var cast_mana_spent: float = 0.0
var cast_remaining: float = 0.0
var cast_total: float = 0.0
var cast_aim_dir: Vector2 = Vector2.RIGHT

# Gathering channel (interrupted cleanly on movement, jump, dodge, or taking damage).
var gather_node_uid: String = ""
var gather_node_cfg: GatheringNodeConfig = null
var gather_remaining: float = 0.0
var gather_total: float = 0.0
var gather_start_pos: Vector2 = Vector2.ZERO
var gather_tool_tier: int = 0

# Corpse Skinning channel (Slice 0.21 — same movement/jump/dodge/damage interruption rules as gathering).
var skin_corpse_uid: int = 0
var skin_mob_cfg: MobConfig = null
var skin_remaining: float = 0.0
var skin_total: float = 0.0
var skin_start_pos: Vector2 = Vector2.ZERO
var skin_tool_tier: int = 0

# Subterranean Fishing state machine (Slice 0.22 — light bite-timing reaction loop).
var fishing_phase: FishingPhase = FishingPhase.NONE
var fishing_pool_uid: String = ""
var fishing_pool_cfg: FishingPoolConfig = null
var fishing_bobber_pos: Vector2 = Vector2.ZERO
var fishing_start_pos: Vector2 = Vector2.ZERO
var fishing_timer: float = 0.0
var fishing_bite_window_total: float = FISHING_BITE_WINDOW_SEC
var fishing_bite_bonus_sec: float = 0.0
var fishing_tool_tier: int = 0
## Brief non-blocking upward rod-jerk celebration after a successful catch (0.42s).
var fishing_reel_burst_timer: float = 0.0
var fishing_reel_burst_tier: int = 0
var fishing_reel_burst_pos: Vector2 = Vector2.ZERO

# Server-authoritative Crafting channel (Slice 0.24 — zero ingredients consumed until 100%).
var craft_recipe_id: String = ""
var craft_recipe_cfg: RecipeConfig = null
var craft_remaining: float = 0.0
var craft_total: float = 0.0
var craft_start_pos: Vector2 = Vector2.ZERO

# Cached Maintenance Kit & Well-Fed max-vital contributions so expiry clamps HP/MP cleanly.
var _cached_kit_max_hp: float = 0.0
var _cached_kit_max_mana: float = 0.0
var _cached_wf_max_hp: float = 0.0
var _cached_wf_max_mana: float = 0.0

# Per-mob bump damage grace timers (mob_uid -> remaining seconds)
var _bump_grace: Dictionary = {}


func configure(
	cfg: ClassConfig,
	char_level: int,
	refill_vitals: bool = true,
	equip_bonuses: Dictionary = {},
	ranks: Dictionary = {}
) -> void:
	class_config = cfg
	level = maxi(1, char_level)
	if not equip_bonuses.is_empty():
		equip_bonus_hp = float(equip_bonuses.get("hp", 0.0))
		equip_bonus_damage = float(equip_bonuses.get("damage", 0.0))
		equip_bonus_defense = float(equip_bonuses.get("defense", 0.0))
		equipped_weapon = equip_bonuses.get("weapon_cfg", null) as ItemConfig
		equipped_offhand_weapon = equip_bonuses.get("offhand_weapon_cfg", null) as ItemConfig
	else:
		equipped_weapon = null
		equipped_offhand_weapon = null
	talent_ranks = ranks.duplicate()
	_recompute_max_vitals(refill_vitals)
	if refill_vitals:
		clear_transient_combat()


func apply_equipment_bonuses(bonuses: Dictionary) -> void:
	var old_max_hp: float = max_hp
	var prev_weapon: ItemConfig = equipped_weapon
	equip_bonus_hp = float(bonuses.get("hp", 0.0))
	equip_bonus_damage = float(bonuses.get("damage", 0.0))
	equip_bonus_defense = float(bonuses.get("defense", 0.0))
	equipped_weapon = bonuses.get("weapon_cfg", null) as ItemConfig
	equipped_offhand_weapon = bonuses.get("offhand_weapon_cfg", null) as ItemConfig
	if equipped_weapon != prev_weapon:
		melee_combo_step = 0
		melee_combo_reset_timer = 0.0
	_recompute_max_vitals(false)
	if max_hp > old_max_hp:
		hp = minf(max_hp, hp + (max_hp - old_max_hp))
	else:
		hp = minf(hp, max_hp)


func apply_talent_ranks(ranks: Dictionary) -> void:
	talent_ranks = ranks.duplicate()


func update_level(char_level: int, heal_to_full: bool = false) -> void:
	if class_config == null:
		return
	var old_max_hp: float = max_hp
	var old_max_mana: float = max_mana
	level = maxi(1, char_level)
	_recompute_max_vitals(false)
	if heal_to_full:
		hp = max_hp
		mana = max_mana
	else:
		if max_hp > old_max_hp:
			hp = minf(max_hp, hp + (max_hp - old_max_hp))
		if max_mana > old_max_mana:
			mana = minf(max_mana, mana + (max_mana - old_max_mana))


func revive_partial(hp_ratio: float = 0.5, mana_ratio: float = 0.5) -> void:
	clear_transient_combat()
	_recompute_max_vitals(false)
	hp = maxf(1.0, roundf(max_hp * clampf(hp_ratio, 0.1, 1.0)))
	mana = roundf(max_mana * clampf(mana_ratio, 0.0, 1.0)) if (class_config != null and class_config.uses_mana) else 0.0


func _recompute_max_vitals(refill: bool) -> void:
	if class_config == null:
		return
	var kit: Dictionary = status_effects.get_maintenance_kit_bonuses()
	var wf: Dictionary = status_effects.get_well_fed_bonuses()
	var kit_hp: float = float(kit["max_hp"])
	var kit_mp: float = float(kit["max_mana"]) if class_config.uses_mana else 0.0
	var wf_hp: float = float(wf["max_hp"])
	var wf_mp: float = float(wf["max_mana"]) if class_config.uses_mana else 0.0
	_cached_kit_max_hp = kit_hp
	_cached_kit_max_mana = kit_mp
	_cached_wf_max_hp = wf_hp
	_cached_wf_max_mana = wf_mp
	max_hp = class_config.get_max_hp_for_level(level) + equip_bonus_hp + kit_hp + wf_hp
	max_mana = (class_config.get_max_mana_for_level(level) + kit_mp + wf_mp) if class_config.uses_mana else 0.0
	if refill:
		hp = max_hp
		mana = max_mana
	else:
		hp = minf(hp, max_hp)
		mana = minf(mana, max_mana)


func refresh_kit_vitals() -> void:
	if class_config == null:
		return
	var kit: Dictionary = status_effects.get_maintenance_kit_bonuses()
	var wf: Dictionary = status_effects.get_well_fed_bonuses()
	var kit_hp: float = float(kit["max_hp"])
	var kit_mp: float = float(kit["max_mana"]) if class_config.uses_mana else 0.0
	var wf_hp: float = float(wf["max_hp"])
	var wf_mp: float = float(wf["max_mana"]) if class_config.uses_mana else 0.0
	if (
		is_equal_approx(kit_hp, _cached_kit_max_hp)
		and is_equal_approx(kit_mp, _cached_kit_max_mana)
		and is_equal_approx(wf_hp, _cached_wf_max_hp)
		and is_equal_approx(wf_mp, _cached_wf_max_mana)
	):
		return
	var old_max_hp: float = max_hp
	var old_max_mana: float = max_mana
	_recompute_max_vitals(false)
	if max_hp > old_max_hp:
		hp = minf(max_hp, hp + (max_hp - old_max_hp))
	else:
		hp = minf(hp, max_hp)
	if class_config.uses_mana:
		if max_mana > old_max_mana:
			mana = minf(max_mana, mana + (max_mana - old_max_mana))
		else:
			mana = minf(mana, max_mana)


func get_total_defense() -> float:
	var kit: Dictionary = status_effects.get_maintenance_kit_bonuses()
	return equip_bonus_defense + float(kit["defense"])


func clear_transient_combat() -> void:
	combat_timer = 0.0
	block_timer = 0.0
	bump_immunity_timer = 0.0
	attack_recovery_timer = 0.0
	melee_combo_step = 0
	melee_combo_reset_timer = 0.0
	shield_hp = 0.0
	shield_timer = 0.0
	chi_empowered_timer = 0.0
	status_effects.clear_combat_effects_preserve_kits()
	casting_skill = null
	cast_slot_index = -1
	cast_mana_spent = 0.0
	cast_remaining = 0.0
	cast_total = 0.0
	cancel_gather_channel()
	cancel_skin_channel()
	cancel_fishing()
	cancel_craft_channel()
	fishing_reel_burst_timer = 0.0
	_bump_grace.clear()
	for i: int in range(SKILL_SLOT_COUNT):
		cooldowns[i] = 0.0


func is_in_combat() -> bool:
	return combat_timer > 0.0


func is_blocking() -> bool:
	return block_timer > 0.0


func has_bump_immunity() -> bool:
	return bump_immunity_timer > 0.0 or block_timer > 0.0


func grant_bump_immunity(duration_sec: float) -> void:
	if duration_sec > 0.0:
		bump_immunity_timer = maxf(bump_immunity_timer, duration_sec)


func is_in_recovery() -> bool:
	return attack_recovery_timer > 0.0


## Cancels an active windup cast (e.g. Pyroclasm 0.40s) via defensive Blink/Dodge:
## refunds spent Mana and sets a brief 0.5s lockout cooldown on the cancelled slot.
func cancel_active_cast_with_refund() -> Dictionary:
	if casting_skill == null:
		return {"cancelled": false}
	var cancelled_name: String = casting_skill.display_name
	var refunded: float = 0.0
	if class_config != null and class_config.uses_mana and cast_mana_spent > 0.0:
		refunded = refund_mana(cast_mana_spent)
	if cast_slot_index >= 0 and cast_slot_index < SKILL_SLOT_COUNT:
		cooldowns[cast_slot_index] = CAST_CANCEL_LOCKOUT_SEC
	casting_skill = null
	cast_slot_index = -1
	cast_mana_spent = 0.0
	cast_remaining = 0.0
	cast_total = 0.0
	return {
		"cancelled": true,
		"skill_name": cancelled_name,
		"mana_refunded": refunded,
	}


## Called when Dodge Roll begins: cancels basic attack recovery and active cast windups.
func on_dodge_roll_started() -> Dictionary:
	attack_recovery_timer = 0.0
	cancel_fishing()
	cancel_craft_channel()
	fishing_reel_burst_timer = 0.0
	return cancel_active_cast_with_refund()


func is_chi_empowered() -> bool:
	return chi_empowered_timer > 0.0


func is_stealthed() -> bool:
	return status_effects.is_stealthed()


func get_threat_multiplier() -> float:
	return class_config.threat_multiplier if class_config != null else 1.0


func is_gathering() -> bool:
	return gather_node_cfg != null and gather_remaining > 0.0


func is_skinning() -> bool:
	return skin_mob_cfg != null and skin_remaining > 0.0


func is_fishing() -> bool:
	return fishing_phase != FishingPhase.NONE and fishing_pool_cfg != null


func is_fishing_bite() -> bool:
	return fishing_phase == FishingPhase.BITE and fishing_pool_cfg != null


func is_crafting() -> bool:
	return craft_recipe_cfg != null and craft_remaining > 0.0


func is_channeling_interact() -> bool:
	return is_gathering() or is_skinning() or is_fishing() or is_crafting()


func grant_chi_empowerment() -> void:
	chi_empowered_timer = CHI_EMPOWER_DURATION_SEC


func consume_chi_empowerment() -> float:
	if chi_empowered_timer > 0.0:
		chi_empowered_timer = 0.0
		return CHI_EMPOWER_MULTIPLIER
	return 1.0


## Refreshes Spirit Barrier duration and takes max(current_shield, new_shield) — never stacks infinitely.
func apply_shield(amount: float, duration: float) -> float:
	var rounded: float = roundf(maxf(0.0, amount))
	shield_hp = maxf(shield_hp, rounded)
	shield_timer = maxf(shield_timer, duration)
	return shield_hp


func apply_heal(amount: float) -> float:
	var before: float = hp
	hp = minf(max_hp, hp + roundf(maxf(0.0, amount)))
	return hp - before


func refund_mana(amount: float) -> float:
	if class_config == null or not class_config.uses_mana or amount <= 0.0:
		return 0.0
	var before: float = mana
	mana = minf(max_mana, mana + amount)
	return mana - before


func start_gather_channel(node_uid: String, node_cfg: GatheringNodeConfig, start_pos: Vector2, tool_tier: int = 0) -> void:
	cancel_skin_channel()
	cancel_fishing()
	cancel_craft_channel()
	fishing_reel_burst_timer = 0.0
	gather_node_uid = node_uid
	gather_node_cfg = node_cfg
	gather_tool_tier = clampi(tool_tier, 0, 2)
	gather_total = maxf(0.1, node_cfg.channel_duration * ProfessionService.get_tool_channel_multiplier(gather_tool_tier))
	gather_remaining = gather_total
	gather_start_pos = start_pos


func cancel_gather_channel() -> bool:
	var was_gathering: bool = gather_node_cfg != null
	gather_node_uid = ""
	gather_node_cfg = null
	gather_remaining = 0.0
	gather_total = 0.0
	gather_tool_tier = 0
	return was_gathering


func start_skin_channel(corpse_uid: int, mob_cfg: MobConfig, start_pos: Vector2, tool_tier: int = 0) -> void:
	cancel_gather_channel()
	cancel_fishing()
	cancel_craft_channel()
	fishing_reel_burst_timer = 0.0
	skin_corpse_uid = corpse_uid
	skin_mob_cfg = mob_cfg
	skin_tool_tier = clampi(tool_tier, 0, 2)
	skin_total = maxf(0.1, SKIN_CHANNEL_DURATION_SEC * ProfessionService.get_tool_channel_multiplier(skin_tool_tier))
	skin_remaining = skin_total
	skin_start_pos = start_pos


func cancel_skin_channel() -> bool:
	var was_skinning: bool = skin_mob_cfg != null
	skin_corpse_uid = 0
	skin_mob_cfg = null
	skin_remaining = 0.0
	skin_total = 0.0
	skin_tool_tier = 0
	return was_skinning


func start_fishing(
	pool_uid: String,
	pool_cfg: FishingPoolConfig,
	bobber_pos: Vector2,
	start_pos: Vector2,
	wait_sec_override: float = -1.0,
	bite_window_bonus: float = 0.0,
	tool_tier: int = 0
) -> void:
	cancel_gather_channel()
	cancel_skin_channel()
	cancel_craft_channel()
	fishing_reel_burst_timer = 0.0
	fishing_phase = FishingPhase.WAITING
	fishing_pool_uid = pool_uid
	fishing_pool_cfg = pool_cfg
	fishing_bobber_pos = bobber_pos
	fishing_start_pos = start_pos
	fishing_tool_tier = clampi(tool_tier, 0, 2)
	fishing_bite_bonus_sec = maxf(0.0, bite_window_bonus)
	fishing_bite_window_total = FISHING_BITE_WINDOW_SEC + fishing_bite_bonus_sec
	fishing_timer = wait_sec_override if wait_sec_override > 0.0 else randf_range(FISHING_WAIT_MIN_SEC, FISHING_WAIT_MAX_SEC)


func cancel_fishing() -> bool:
	var was_fishing: bool = fishing_phase != FishingPhase.NONE
	fishing_phase = FishingPhase.NONE
	fishing_pool_uid = ""
	fishing_pool_cfg = null
	fishing_bobber_pos = Vector2.ZERO
	fishing_timer = 0.0
	fishing_bite_bonus_sec = 0.0
	fishing_tool_tier = 0
	return was_fishing


func trigger_fishing_reel_burst(tool_tier: int, start_pos: Vector2) -> void:
	fishing_reel_burst_timer = FISHING_REEL_BURST_SEC
	fishing_reel_burst_tier = clampi(tool_tier, 0, 2)
	fishing_reel_burst_pos = start_pos


func start_craft_channel(recipe: RecipeConfig, start_pos: Vector2) -> float:
	cancel_gather_channel()
	cancel_skin_channel()
	cancel_fishing()
	fishing_reel_burst_timer = 0.0
	if recipe == null:
		return 0.0
	craft_recipe_id = recipe.recipe_id
	craft_recipe_cfg = recipe
	craft_total = recipe.get_craft_duration_sec()
	craft_remaining = craft_total
	craft_start_pos = start_pos
	return craft_total


func cancel_craft_channel() -> bool:
	var was_crafting: bool = craft_recipe_cfg != null
	craft_recipe_id = ""
	craft_recipe_cfg = null
	craft_remaining = 0.0
	craft_total = 0.0
	return was_crafting


func get_active_activity_kind() -> int:
	if gather_node_cfg != null:
		match gather_node_cfg.profession_id:
			"mining":
				return int(ActivityKind.MINING)
			"logging":
				return int(ActivityKind.LOGGING)
			"botany":
				return int(ActivityKind.BOTANY)
			_:
				return int(ActivityKind.MINING)
	if skin_mob_cfg != null:
		return int(ActivityKind.SKINNING)
	if fishing_phase != FishingPhase.NONE and fishing_pool_cfg != null:
		return int(ActivityKind.FISHING_WAIT)
	if craft_recipe_cfg != null:
		return craft_recipe_cfg.get_craft_activity_kind()
	if fishing_reel_burst_timer > 0.0:
		return int(ActivityKind.FISHING_REEL)
	return int(ActivityKind.NONE)


func get_active_activity_tool_tier() -> int:
	if gather_node_cfg != null:
		return clampi(gather_tool_tier, 0, 2)
	if skin_mob_cfg != null:
		return clampi(skin_tool_tier, 0, 2)
	if fishing_phase != FishingPhase.NONE and fishing_pool_cfg != null:
		return clampi(fishing_tool_tier, 0, 2)
	if fishing_reel_burst_timer > 0.0:
		return clampi(fishing_reel_burst_tier, 0, 2)
	return 0


func reel_fishing() -> Dictionary:
	if fishing_phase == FishingPhase.BITE and fishing_pool_cfg != null:
		var cfg: FishingPoolConfig = fishing_pool_cfg
		var puid: String = fishing_pool_uid
		var bpos: Vector2 = fishing_bobber_pos
		var t_tier: int = fishing_tool_tier
		cancel_fishing()
		return {"outcome": "catch", "pool_uid": puid, "pool_cfg": cfg, "bobber_pos": bpos, "tool_tier": t_tier}
	if fishing_phase == FishingPhase.WAITING:
		cancel_fishing()
		return {"outcome": "early", "reason": "Reeled too early — wait for the splash!"}
	return {"outcome": "none"}


func get_cast_progress() -> float:
	if casting_skill != null and cast_total > 0.001:
		return clampf(1.0 - (cast_remaining / cast_total), 0.0, 1.0)
	if craft_recipe_cfg != null and craft_total > 0.001:
		return clampf(1.0 - (craft_remaining / craft_total), 0.0, 1.0)
	if gather_node_cfg != null and gather_total > 0.001:
		return clampf(1.0 - (gather_remaining / gather_total), 0.0, 1.0)
	if skin_mob_cfg != null and skin_total > 0.001:
		return clampf(1.0 - (skin_remaining / skin_total), 0.0, 1.0)
	return 0.0


func get_channel_label() -> String:
	if casting_skill != null:
		return "Casting %s..." % casting_skill.display_name
	if craft_recipe_cfg != null:
		return "Crafting %s..." % craft_recipe_cfg.display_name
	if gather_node_cfg != null:
		return "Gathering %s..." % gather_node_cfg.display_name
	if skin_mob_cfg != null:
		return "Skinning %s..." % skin_mob_cfg.display_name
	return ""


func enter_combat() -> void:
	var timeout: float = class_config.combat_timeout_sec if class_config != null else 5.0
	combat_timer = maxf(combat_timer, timeout)


func consume_next_melee_combo_step() -> int:
	var step: int = melee_combo_step
	melee_combo_step = 1 - step
	melee_combo_reset_timer = MELEE_COMBO_RESET_SEC
	return step


## Single talent- & weapon-ready stat resolution point: applies weapon archetype,
## Dual-Wield Dagger haste, equipment bonus damage, and active talent ranks identically on Server and Client HUD.
func resolve_skill_stats(skill: SkillConfig) -> Dictionary:
	var active_class_id: String = class_config.class_id if class_config != null else ""
	var kit_bonuses: Dictionary = status_effects.get_maintenance_kit_bonuses()
	var wf_bonuses: Dictionary = status_effects.get_well_fed_bonuses()
	return compute_resolved_skill_stats(
		skill,
		active_class_id,
		talent_ranks,
		equip_bonus_damage,
		equipped_weapon,
		equipped_offhand_weapon,
		kit_bonuses,
		wf_bonuses,
		prism_flare_aura_active
	)


static func compute_resolved_skill_stats(
	skill: SkillConfig,
	active_class_id: String,
	ranks: Dictionary,
	bonus_damage: float,
	weapon_cfg: ItemConfig = null,
	offhand_weapon_cfg: ItemConfig = null,
	kit_bonuses: Dictionary = {},
	well_fed_bonuses: Dictionary = {},
	flare_aura_active: bool = false
) -> Dictionary:
	var flare_mult: float = PRISM_FLARE_DAMAGE_MULT if flare_aura_active else 1.0
	var dmg_pct: float = 0.0
	var cd_flat: float = 0.0
	var shield_pct: float = 0.0
	var heal_pct: float = 0.0
	var mana_refund_flat: float = 0.0
	var wf_all_dmg: float = float(well_fed_bonuses.get("all_damage", 0.0))
	var kit_melee: float = float(kit_bonuses.get("melee_damage", 0.0)) + wf_all_dmg
	var kit_ranged: float = float(kit_bonuses.get("ranged_damage", 0.0)) + wf_all_dmg
	var kit_spell_heal: float = float(kit_bonuses.get("spell_heal_power", 0.0)) + wf_all_dmg

	for tid_val: Variant in ranks.keys():
		var tid: String = str(tid_val)
		var rank: int = int(ranks[tid])
		if rank <= 0:
			continue
		var tcfg: TalentConfig = TalentRegistry.get_talent(tid)
		if tcfg == null or tcfg.class_id != active_class_id:
			continue
		if not tcfg.target_skill_id.is_empty() and tcfg.target_skill_id != skill.skill_id:
			continue
		dmg_pct += tcfg.damage_pct_per_rank * float(rank)
		cd_flat += tcfg.cooldown_flat_per_rank * float(rank)
		shield_pct += tcfg.shield_pct_per_rank * float(rank)
		heal_pct += tcfg.heal_pct_per_rank * float(rank)
		mana_refund_flat += tcfg.mana_refund_flat_per_rank * float(rank)

	# Slot 0 (LMB Basic Attack) is deterministically driven by the equipped weapon archetype
	# (or canonical Nunchucks/Unarmed 0.40s / 0.75x when unarmed or weapon is broken).
	if skill.slot_index == 0:
		var w_prof: Dictionary = (
			weapon_cfg.get_effective_attack_profile()
			if weapon_cfg != null
			else ItemConfig.get_archetype_defaults(ItemConfig.WeaponType.NUNCHUCKS)
		)
		var is_dw_daggers: bool = (
			weapon_cfg != null
			and offhand_weapon_cfg != null
			and weapon_cfg.weapon_type == ItemConfig.WeaponType.DAGGER
			and offhand_weapon_cfg.weapon_type == ItemConfig.WeaponType.DAGGER
		)
		var w_mult: float = float(w_prof["damage_mult"])
		var w_interval: float = float(w_prof["interval"]) * (ItemConfig.DUAL_WIELD_SPEED_MULT if is_dw_daggers else 1.0)
		var w_recovery: float = float(w_prof["recovery"])
		var w_ranged: bool = bool(w_prof["is_ranged"])
		var w_range_px: float = float(w_prof["range_px"])
		var w_hitbox_h: float = float(w_prof.get("hitbox_h", 28.0))
		var w_heavy: bool = bool(w_prof["is_heavy"]) or skill.is_heavy_hit
		var w_kb_mult: float = float(w_prof["knockback_mult"])
		var w_anim_dur: float = float(w_prof["anim_duration"]) * (ItemConfig.DUAL_WIELD_SPEED_MULT if is_dw_daggers else 1.0)
		var w_type_id: int = int(w_prof["weapon_type"])
		var kit_basic_bonus: float = 0.0
		if w_ranged or w_type_id == int(ItemConfig.WeaponType.STAFF_2H):
			# Guardrail: Treated Bowstring Oil boosts Bow/Wand ranged attacks AND STAFF_2H attacks.
			kit_basic_bonus += float(kit_bonuses.get("ranged_damage", 0.0))
		if not w_ranged:
			kit_basic_bonus += float(kit_bonuses.get("melee_damage", 0.0))
		kit_basic_bonus += wf_all_dmg
		var base_plus_gear: float = skill.base_damage + (bonus_damage if skill.base_damage > 0.0 else 0.0)
		var final_dmg: float = maxf(1.0, roundf((base_plus_gear * w_mult + kit_basic_bonus) * (1.0 + dmg_pct) * flare_mult))

		var final_kb: Vector2 = Vector2.ZERO
		var final_stagger: float = 0.0
		var final_hitstun: float = 0.0
		if not w_ranged:
			var base_kb: Vector2 = skill.knockback if skill.knockback.length_squared() > 1.0 else Vector2(180.0, -85.0)
			final_kb = Vector2(base_kb.x * w_kb_mult, base_kb.y * clampf(w_kb_mult, 0.75, 1.25))
			final_stagger = 0.22 if w_heavy else (skill.stagger_duration if skill.stagger_duration > 0.0 else 0.10)
			final_hitstun = skill.knockback_hitstun_sec if skill.knockback_hitstun_sec > 0.0 else 0.18

		return {
			"damage": final_dmg,
			"damage_mult": 1.0 + dmg_pct,
			"weapon_damage_mult": w_mult,
			"cooldown": maxf(0.15, w_interval + cd_flat),
			"recovery": w_recovery,
			"mana_cost": 0.0,
			"stagger": final_stagger,
			"knockback": final_kb,
			"knockback_hitstun": final_hitstun,
			"shield": roundf(skill.shield_amount * (1.0 + shield_pct)),
			"heal": roundf(skill.heal_amount * (1.0 + heal_pct)),
			"heal_mult": 1.0 + heal_pct,
			"mana_refund": skill.mana_refund_on_hit + mana_refund_flat,
			"is_ranged": w_ranged,
			"range_px": w_range_px,
			"hitbox_h": w_hitbox_h,
			"is_heavy": w_heavy,
			"is_dual_wield": is_dw_daggers,
			"proj_speed": float(w_prof["proj_speed"]),
			"proj_radius": float(w_prof["proj_radius"]),
			"proj_tint": w_prof["proj_tint"] as Color,
			"weapon_sfx": str(w_prof["sfx"]),
			"weapon_type": int(w_prof["weapon_type"]),
			"anim_duration": w_anim_dur,
		}

	var kit_skill_dmg: float = 0.0
	if skill.base_damage > 0.0:
		match skill.delivery_type:
			SkillConfig.DeliveryType.MELEE_ARC, SkillConfig.DeliveryType.DASH_MELEE:
				kit_skill_dmg += float(kit_bonuses.get("melee_damage", 0.0))
				if weapon_cfg != null and weapon_cfg.weapon_type == ItemConfig.WeaponType.STAFF_2H:
					kit_skill_dmg += float(kit_bonuses.get("ranged_damage", 0.0))
			SkillConfig.DeliveryType.PROJECTILE, SkillConfig.DeliveryType.SOUL_SIPHON, SkillConfig.DeliveryType.GROUND_AOE:
				kit_skill_dmg += float(kit_bonuses.get("spell_heal_power", 0.0))
				if skill.mana_cost <= 0.0:
					kit_skill_dmg += float(kit_bonuses.get("ranged_damage", 0.0))
			SkillConfig.DeliveryType.PLACE_TRAP:
				kit_skill_dmg += float(kit_bonuses.get("ranged_damage", 0.0))
		kit_skill_dmg += wf_all_dmg
	var base_plus_gear_s: float = skill.base_damage + ((bonus_damage + kit_skill_dmg) if skill.base_damage > 0.0 else 0.0)
	var base_shield_s: float = (skill.shield_amount + kit_spell_heal) if skill.shield_amount > 0.0 else 0.0
	var base_heal_s: float = (skill.heal_amount + kit_spell_heal) if skill.heal_amount > 0.0 else 0.0
	var hot_mult_bonus: float = (kit_spell_heal / 12.0) * 0.25 if (kit_spell_heal > 0.0 and skill.delivery_type == SkillConfig.DeliveryType.HOT_ALLY) else 0.0
	return {
		"damage": roundf(base_plus_gear_s * (1.0 + dmg_pct) * flare_mult),
		"damage_mult": (1.0 + dmg_pct) * flare_mult,
		"cooldown": maxf(0.15, skill.cooldown + cd_flat),
		"recovery": skill.recovery_duration,
		"mana_cost": skill.mana_cost,
		"stagger": skill.stagger_duration,
		"knockback": skill.knockback,
		"knockback_hitstun": skill.knockback_hitstun_sec,
		"shield": roundf(base_shield_s * (1.0 + shield_pct)),
		"heal": roundf(base_heal_s * (1.0 + heal_pct)),
		"heal_mult": 1.0 + heal_pct + hot_mult_bonus,
		"mana_refund": skill.mana_refund_on_hit + mana_refund_flat,
		"is_ranged": skill.delivery_type == SkillConfig.DeliveryType.PROJECTILE or skill.delivery_type == SkillConfig.DeliveryType.SOUL_SIPHON,
		"range_px": skill.projectile_range if (skill.delivery_type == SkillConfig.DeliveryType.PROJECTILE or skill.delivery_type == SkillConfig.DeliveryType.SOUL_SIPHON) else skill.hitbox_size.x,
		"is_heavy": skill.is_heavy_hit,
	}


## Extracts active Maintenance Kit, Well-Fed, and buff display metadata from a replicated
## PlayerSnapshot.statuses array ([effect_id, remaining_sec, duration_sec, stacks]).
static func extract_status_bonuses_from_packet(statuses: Array) -> Dictionary:
	var kit_bonuses: Dictionary = {
		"effect_id": "",
		"display_name": "",
		"remaining_sec": 0.0,
		"melee_damage": 0.0,
		"ranged_damage": 0.0,
		"spell_heal_power": 0.0,
		"defense": 0.0,
		"max_hp": 0.0,
		"max_mana": 0.0,
	}
	var wf_bonuses: Dictionary = {
		"effect_id": "",
		"display_name": "",
		"remaining_sec": 0.0,
		"max_hp": 0.0,
		"max_mana": 0.0,
		"all_damage": 0.0,
		"ooc_hp_regen": 0.0,
	}
	var active_buffs: Array[Dictionary] = []

	for entry_val: Variant in statuses:
		if not (entry_val is Array):
			continue
		var arr: Array = entry_val as Array
		if arr.size() < 4:
			continue
		var eid: String = str(arr[0])
		var rem_sec: float = maxf(0.0, float(arr[1]))
		var dur_sec: float = maxf(0.1, float(arr[2]))
		var stacks: int = maxi(1, int(arr[3]))
		var cfg: StatusEffectConfig = StatusEffectRegistry.get_effect(eid)
		if cfg == null:
			continue
		if cfg.is_maintenance_kit:
			kit_bonuses["effect_id"] = cfg.effect_id
			kit_bonuses["display_name"] = cfg.display_name
			kit_bonuses["remaining_sec"] = rem_sec
			kit_bonuses["melee_damage"] = cfg.bonus_melee_damage
			kit_bonuses["ranged_damage"] = cfg.bonus_ranged_damage
			kit_bonuses["spell_heal_power"] = cfg.bonus_spell_heal_power
			kit_bonuses["defense"] = cfg.bonus_defense
			kit_bonuses["max_hp"] = cfg.bonus_max_hp
			kit_bonuses["max_mana"] = cfg.bonus_max_mana
		if cfg.is_well_fed:
			wf_bonuses["effect_id"] = cfg.effect_id
			wf_bonuses["display_name"] = cfg.display_name
			wf_bonuses["remaining_sec"] = rem_sec
			wf_bonuses["max_hp"] = cfg.bonus_max_hp
			wf_bonuses["max_mana"] = cfg.bonus_max_mana
			wf_bonuses["all_damage"] = cfg.bonus_all_damage
			wf_bonuses["ooc_hp_regen"] = cfg.bonus_ooc_hp_regen
		active_buffs.append({
			"effect_id": cfg.effect_id,
			"display_name": cfg.display_name,
			"badge_code": cfg.badge_code,
			"accent_color": cfg.badge_color,
			"remaining_sec": rem_sec,
			"duration_sec": dur_sec,
			"stacks": stacks,
			"is_well_fed": cfg.is_well_fed,
			"is_maintenance_kit": cfg.is_maintenance_kit,
			"category": int(cfg.category),
			"config": cfg,
		})

	return {
		"kit": kit_bonuses,
		"well_fed": wf_bonuses,
		"active_buffs": active_buffs,
	}


## Single-source-of-truth live character stat summary shared by CharacterSheetPanel (Tab 1)
## and verification suites — mirrors server PlayerCombatState & InventoryService math 1:1.
static func compute_character_stat_summary(
	cls_cfg: ClassConfig,
	char_level: int,
	equipped_dict: Dictionary,
	ranks: Dictionary = {},
	statuses: Array = [],
	flare_aura_active: bool = false
) -> Dictionary:
	var lv: int = maxi(1, char_level)
	var active_class_id: String = cls_cfg.class_id if cls_cfg != null else ""
	var eq_bonuses: Dictionary = InventoryService.compute_equipped_payload_bonuses(equipped_dict, active_class_id)
	var status_info: Dictionary = extract_status_bonuses_from_packet(statuses)
	var kit_bonuses: Dictionary = status_info["kit"] as Dictionary
	var wf_bonuses: Dictionary = status_info["well_fed"] as Dictionary

	var equip_hp: float = float(eq_bonuses.get("hp", 0.0))
	var equip_damage: float = float(eq_bonuses.get("damage", 0.0))
	var equip_defense: float = float(eq_bonuses.get("defense", 0.0))
	var weapon_cfg: ItemConfig = eq_bonuses.get("weapon_cfg", null) as ItemConfig
	var offhand_weapon_cfg: ItemConfig = eq_bonuses.get("offhand_weapon_cfg", null) as ItemConfig
	var is_dual_wield: bool = bool(eq_bonuses.get("is_dual_wield", false))

	var base_hp: float = cls_cfg.get_max_hp_for_level(lv) if cls_cfg != null else 100.0
	var kit_hp: float = float(kit_bonuses["max_hp"])
	var wf_hp: float = float(wf_bonuses["max_hp"])
	var calc_max_hp: float = base_hp + equip_hp + kit_hp + wf_hp

	var uses_mana: bool = cls_cfg != null and cls_cfg.uses_mana
	var base_mana: float = cls_cfg.get_max_mana_for_level(lv) if uses_mana else 0.0
	var kit_mana: float = float(kit_bonuses["max_mana"]) if uses_mana else 0.0
	var wf_mana: float = float(wf_bonuses["max_mana"]) if uses_mana else 0.0
	var calc_max_mana: float = (base_mana + kit_mana + wf_mana) if uses_mana else 0.0

	var kit_def: float = float(kit_bonuses["defense"])
	var total_defense: float = equip_defense + kit_def

	var block_reduction: float = 0.0
	var block_skill_name: String = ""
	if cls_cfg != null:
		for sk: SkillConfig in cls_cfg.skills:
			if sk != null and sk.block_damage_reduction > block_reduction:
				block_reduction = sk.block_damage_reduction
				block_skill_name = sk.display_name

	var base_ooc_hp_regen: float = cls_cfg.ooc_hp_regen_per_sec if cls_cfg != null else 14.0
	var wf_ooc_hp_regen: float = float(wf_bonuses["ooc_hp_regen"])
	var ooc_hp_regen: float = base_ooc_hp_regen + wf_ooc_hp_regen
	var ooc_mana_regen: float = cls_cfg.ooc_mana_regen_per_sec if uses_mana else 0.0
	var in_combat_mana_regen: float = cls_cfg.in_combat_mana_regen_per_sec if uses_mana else 0.0

	var mcfg: MovementConfig = cls_cfg.movement_config if cls_cfg != null else null
	var dodge_cd: float = mcfg.dodge_cooldown if mcfg != null else 1.10
	var dodge_dur: float = mcfg.dodge_duration if mcfg != null else 0.26
	var dodge_iframes: float = mcfg.dodge_iframe_duration if mcfg != null else 0.22
	var dodge_spd: float = mcfg.dodge_speed if mcfg != null else 380.0

	# Inspect raw equipped mainhand/offhand items (including broken durability == 0 detection) and gear durability.
	var raw_mh_cfg: ItemConfig = null
	var raw_mh_broken: bool = false
	var raw_mh_entry: Dictionary = {}
	var raw_oh_cfg: ItemConfig = null
	var raw_oh_broken: bool = false
	var raw_oh_entry: Dictionary = {}
	var equipped_count: int = 0
	var intact_count: int = 0
	var low_count: int = 0
	var broken_count: int = 0
	var lowest_pct: int = 100
	var durability_slots: Array[Dictionary] = []

	for slot_key: String in InventoryService.EQUIP_SLOT_ORDER:
		if not equipped_dict.has(slot_key):
			continue
		var d: Dictionary = equipped_dict[slot_key] as Dictionary
		var iid: String = str(d.get("item_id", ""))
		if iid.is_empty():
			continue
		var icfg: ItemConfig = ItemRegistry.get_item(iid)
		if icfg == null:
			continue
		var max_dur: int = maxi(1, icfg.max_durability)
		var cur_dur: int = clampi(int(d.get("dur", max_dur)), 0, max_dur)
		var pct: int = int(roundf((float(cur_dur) / float(max_dur)) * 100.0))
		var is_broken: bool = icfg.max_durability > 0 and cur_dur <= 0
		equipped_count += 1
		if is_broken:
			broken_count += 1
			lowest_pct = 0
		else:
			intact_count += 1
			if pct < 30:
				low_count += 1
			lowest_pct = mini(lowest_pct, pct)
		durability_slots.append({
			"slot": slot_key,
			"name": icfg.display_name,
			"dur": cur_dur,
			"max_dur": max_dur,
			"pct": pct,
			"broken": is_broken,
		})
		if slot_key == "weapon":
			raw_mh_cfg = icfg
			raw_mh_broken = is_broken
			raw_mh_entry = d
		elif slot_key == "offhand":
			raw_oh_cfg = icfg
			raw_oh_broken = is_broken
			raw_oh_entry = d

	var is_two_handed: bool = weapon_cfg != null and weapon_cfg.is_two_handed
	var has_shield: bool = (
		raw_oh_cfg != null
		and not raw_oh_broken
		and raw_oh_cfg.weapon_type == ItemConfig.WeaponType.SHIELD
		and bool(InventoryService.can_class_equip(active_class_id, raw_oh_cfg).get("ok", false))
	)
	var has_focus: bool = (
		raw_oh_cfg != null
		and not raw_oh_broken
		and raw_oh_cfg.weapon_type == ItemConfig.WeaponType.FOCUS
		and bool(InventoryService.can_class_equip(active_class_id, raw_oh_cfg).get("ok", false))
	)
	var dw_oh_damage_contrib: float = (
		offhand_weapon_cfg.bonus_damage * ItemConfig.DUAL_WIELD_OFFHAND_DMG_RATIO
		if (is_dual_wield and offhand_weapon_cfg != null)
		else 0.0
	)

	var basic_skill: SkillConfig = cls_cfg.get_skill_in_slot(0) if cls_cfg != null else null
	var resolved_basic: Dictionary = {}
	if basic_skill != null:
		resolved_basic = compute_resolved_skill_stats(
			basic_skill,
			active_class_id,
			ranks,
			equip_damage,
			weapon_cfg,
			offhand_weapon_cfg,
			kit_bonuses,
			wf_bonuses,
			flare_aura_active
		)

	var basic_dmg: float = float(resolved_basic.get("damage", 1.0))
	var basic_interval: float = maxf(0.15, float(resolved_basic.get("cooldown", 0.55)))
	var basic_aps: float = 1.0 / basic_interval
	var basic_dps: float = basic_dmg / basic_interval
	var basic_is_ranged: bool = bool(resolved_basic.get("is_ranged", false))
	var basic_range_px: float = float(resolved_basic.get("range_px", 48.0))
	var basic_hitbox_h: float = float(resolved_basic.get("hitbox_h", 28.0))
	var basic_is_heavy: bool = bool(resolved_basic.get("is_heavy", false))
	var basic_proj_speed: float = float(resolved_basic.get("proj_speed", 0.0))
	var basic_w_mult: float = float(resolved_basic.get("weapon_damage_mult", 1.0))
	var basic_talent_mult: float = float(resolved_basic.get("damage_mult", 1.0))
	var w_type_id: int = int(resolved_basic.get("weapon_type", int(ItemConfig.WeaponType.NUNCHUCKS)))

	var archetype_label: String = "Unarmed (Nunchucks)"
	if is_dual_wield:
		archetype_label = "Dual Daggers"
	elif weapon_cfg != null:
		archetype_label = ItemConfig.get_weapon_type_label(weapon_cfg.weapon_type)
	elif raw_mh_cfg != null and raw_mh_broken:
		archetype_label = "Unarmed (Weapon Broken)"

	var kit_melee: float = float(kit_bonuses["melee_damage"])
	var kit_ranged: float = float(kit_bonuses["ranged_damage"])
	var kit_spell_heal: float = float(kit_bonuses["spell_heal_power"])
	var wf_all_dmg: float = float(wf_bonuses["all_damage"])
	var spell_heal_power: float = equip_damage + kit_spell_heal + wf_all_dmg

	# Summarize active talent totals spent & max class damage/heal/shield bonus for tooltip clarity.
	var total_talents_spent: int = 0
	var talent_dmg_pct_max: float = 0.0
	var talent_heal_pct_max: float = 0.0
	var talent_shield_pct_max: float = 0.0
	for tid_val: Variant in ranks.keys():
		var tid: String = str(tid_val)
		var rnk: int = int(ranks[tid])
		if rnk <= 0:
			continue
		total_talents_spent += rnk
		var tcfg: TalentConfig = TalentRegistry.get_talent(tid)
		if tcfg == null or tcfg.class_id != active_class_id:
			continue
		talent_dmg_pct_max += tcfg.damage_pct_per_rank * float(rnk)
		talent_heal_pct_max += tcfg.heal_pct_per_rank * float(rnk)
		talent_shield_pct_max += tcfg.shield_pct_per_rank * float(rnk)

	return {
		"level": lv,
		"class_id": active_class_id,
		"class_name": cls_cfg.display_name if cls_cfg != null else active_class_id.capitalize(),
		"base_hp": base_hp,
		"equip_hp": equip_hp,
		"kit_hp": kit_hp,
		"well_fed_hp": wf_hp,
		"max_hp": calc_max_hp,
		"uses_mana": uses_mana,
		"base_mana": base_mana,
		"kit_mana": kit_mana,
		"well_fed_mana": wf_mana,
		"max_mana": calc_max_mana,
		"equip_defense": equip_defense,
		"kit_defense": kit_def,
		"total_defense": total_defense,
		"block_reduction": block_reduction,
		"block_skill_name": block_skill_name,
		"base_ooc_hp_regen": base_ooc_hp_regen,
		"well_fed_ooc_hp_regen": wf_ooc_hp_regen,
		"ooc_hp_regen": ooc_hp_regen,
		"ooc_mana_regen": ooc_mana_regen,
		"in_combat_mana_regen": in_combat_mana_regen,
		"dodge_cooldown": dodge_cd,
		"dodge_duration": dodge_dur,
		"dodge_iframe_duration": dodge_iframes,
		"dodge_speed": dodge_spd,
		"equip_damage": equip_damage,
		"weapon_cfg": weapon_cfg,
		"offhand_weapon_cfg": offhand_weapon_cfg,
		"raw_mainhand_cfg": raw_mh_cfg,
		"raw_mainhand_entry": raw_mh_entry,
		"mainhand_broken": raw_mh_broken,
		"raw_offhand_cfg": raw_oh_cfg,
		"raw_offhand_entry": raw_oh_entry,
		"offhand_broken": raw_oh_broken,
		"is_two_handed": is_two_handed,
		"is_dual_wield": is_dual_wield,
		"dw_oh_damage_contrib": dw_oh_damage_contrib,
		"has_shield": has_shield,
		"has_focus": has_focus,
		"archetype_label": archetype_label,
		"weapon_type": w_type_id,
		"basic_skill": basic_skill,
		"basic_base_damage": basic_skill.base_damage if basic_skill != null else 0.0,
		"basic_damage": basic_dmg,
		"basic_interval": basic_interval,
		"basic_attacks_per_sec": basic_aps,
		"basic_dps": basic_dps,
		"basic_is_ranged": basic_is_ranged,
		"basic_range_px": basic_range_px,
		"basic_hitbox_h": basic_hitbox_h,
		"basic_is_heavy": basic_is_heavy,
		"basic_proj_speed": basic_proj_speed,
		"weapon_damage_mult": basic_w_mult,
		"basic_talent_mult": basic_talent_mult,
		"kit_melee_damage": kit_melee,
		"kit_ranged_damage": kit_ranged,
		"kit_spell_heal_power": kit_spell_heal,
		"well_fed_all_damage": wf_all_dmg,
		"spell_heal_power": spell_heal_power,
		"total_talents_spent": total_talents_spent,
		"talent_dmg_pct_sum": talent_dmg_pct_max,
		"talent_heal_pct_sum": talent_heal_pct_max,
		"talent_shield_pct_sum": talent_shield_pct_max,
		"equipped_count": equipped_count,
		"intact_count": intact_count,
		"low_dur_count": low_count,
		"broken_count": broken_count,
		"lowest_dur_pct": lowest_pct,
		"durability_slots": durability_slots,
		"kit_bonuses": kit_bonuses,
		"well_fed_bonuses": wf_bonuses,
		"active_buffs": status_info["active_buffs"],
		"flare_aura_active": flare_aura_active,
	}


func can_use_potion(player: PlayerController) -> Dictionary:
	if player != null and player.is_ghost:
		return {"ok": false, "reason": "Cannot use potions while a Ghost"}
	if potion_cooldown > 0.0:
		return {"ok": false, "reason": "Potion on cooldown (%.1fs)" % potion_cooldown}
	if hp >= max_hp:
		return {"ok": false, "reason": "Already at full HP"}
	return {"ok": true}


func apply_potion_heal(heal_amount: float) -> float:
	var before: float = hp
	hp = minf(max_hp, hp + heal_amount)
	potion_cooldown = POTION_COOLDOWN_SEC
	return hp - before


func can_use_cooked_meal(player: PlayerController) -> Dictionary:
	if player != null and player.is_ghost:
		return {"ok": false, "reason": "Cannot eat while a Ghost."}
	if is_in_combat():
		return {"ok": false, "reason": "Cooked meals can only be eaten Out of Combat."}
	return {"ok": true}


func can_use_triage(player: PlayerController) -> Dictionary:
	if player != null and player.is_ghost:
		return {"ok": false, "reason": "Cannot apply First Aid while a Ghost."}
	if triage_cooldown > 0.0:
		return {"ok": false, "reason": "First Aid on cooldown (%.1fs)" % triage_cooldown}
	return {"ok": true}


func apply_triage_cooldown() -> void:
	triage_cooldown = TRIAGE_COOLDOWN_SEC


func can_use_gadget(player: PlayerController) -> Dictionary:
	if player != null and player.is_ghost:
		return {"ok": false, "reason": "Cannot use gadgets while a Ghost."}
	if gadget_cooldown > 0.0:
		return {"ok": false, "reason": "Gadget on cooldown (%.1fs)" % gadget_cooldown}
	return {"ok": true}


func apply_gadget_cooldown() -> void:
	gadget_cooldown = GADGET_COOLDOWN_SEC


## Steps timers, OOC regeneration, mobile cast windups, and gathering channels.
## Returns Dictionary with optional keys: "completed_cast", "completed_gather", "gather_interrupted".
func tick(delta: float, player: PlayerController) -> Dictionary:
	var out: Dictionary = {}

	for i: int in range(SKILL_SLOT_COUNT):
		if cooldowns[i] > 0.0:
			cooldowns[i] = maxf(0.0, cooldowns[i] - delta)

	if potion_cooldown > 0.0:
		potion_cooldown = maxf(0.0, potion_cooldown - delta)

	if triage_cooldown > 0.0:
		triage_cooldown = maxf(0.0, triage_cooldown - delta)

	if gadget_cooldown > 0.0:
		gadget_cooldown = maxf(0.0, gadget_cooldown - delta)

	if block_timer > 0.0:
		block_timer = maxf(0.0, block_timer - delta)

	if bump_immunity_timer > 0.0:
		bump_immunity_timer = maxf(0.0, bump_immunity_timer - delta)

	if attack_recovery_timer > 0.0:
		attack_recovery_timer = maxf(0.0, attack_recovery_timer - delta)

	if melee_combo_reset_timer > 0.0:
		melee_combo_reset_timer = maxf(0.0, melee_combo_reset_timer - delta)
		if melee_combo_reset_timer <= 0.0:
			melee_combo_step = 0

	if shield_timer > 0.0:
		shield_timer = maxf(0.0, shield_timer - delta)
		if shield_timer <= 0.0:
			shield_hp = 0.0

	if chi_empowered_timer > 0.0:
		chi_empowered_timer = maxf(0.0, chi_empowered_timer - delta)

	if player != null and player.is_ghost:
		combat_timer = 0.0
		player.in_combat = false
		bump_immunity_timer = 0.0
		attack_recovery_timer = 0.0
		melee_combo_step = 0
		melee_combo_reset_timer = 0.0
		player.clear_attack_facing_lock()
		status_effects.clear_combat_effects_preserve_kits()
		refresh_kit_vitals()
		casting_skill = null
		cast_slot_index = -1
		cast_mana_spent = 0.0
		cast_remaining = 0.0
		cast_total = 0.0
		cancel_gather_channel()
		cancel_skin_channel()
		if cancel_fishing():
			out["fishing_cancelled"] = {"reason": "Fishing cancelled."}
		return out

	refresh_kit_vitals()

	if combat_timer > 0.0:
		combat_timer = maxf(0.0, combat_timer - delta)

	var expired_mobs: Array[int] = []
	for mob_uid_val: Variant in _bump_grace.keys():
		var uid: int = int(mob_uid_val)
		var rem: float = float(_bump_grace[uid]) - delta
		if rem <= 0.0:
			expired_mobs.append(uid)
		else:
			_bump_grace[uid] = rem
	for uid: int in expired_mobs:
		_bump_grace.erase(uid)

	if class_config != null:
		if not is_in_combat():
			if hp < max_hp:
				var wf_regen: float = float(status_effects.get_well_fed_bonuses().get("ooc_hp_regen", 0.0))
				hp = minf(max_hp, hp + (class_config.ooc_hp_regen_per_sec + wf_regen) * delta)
			if class_config.uses_mana and mana < max_mana:
				mana = minf(max_mana, mana + class_config.ooc_mana_regen_per_sec * delta)
		elif class_config.uses_mana and mana < max_mana and class_config.in_combat_mana_regen_per_sec > 0.0:
			mana = minf(max_mana, mana + class_config.in_combat_mana_regen_per_sec * delta)

	if player != null:
		player.in_combat = is_in_combat()

	# Check gathering channel progress & interruption (movement, jump, dodge).
	if gather_node_cfg != null:
		var moved: bool = player != null and (
			player.global_position.distance_to(gather_start_pos) > 6.0
			or not player.is_on_floor()
			or player.current_state == PlayerController.MoveState.DODGE_ROLL
		)
		if moved:
			cancel_gather_channel()
			out["gather_interrupted"] = "Gathering interrupted (moved)."
		else:
			gather_remaining -= delta
			if gather_remaining <= 0.0:
				var done_uid: String = gather_node_uid
				var done_cfg: GatheringNodeConfig = gather_node_cfg
				cancel_gather_channel()
				out["completed_gather"] = {
					"node_uid": done_uid,
					"node_cfg": done_cfg,
				}

	# Check corpse skinning channel progress & interruption (identical rules to gathering).
	if skin_mob_cfg != null:
		var moved_skin: bool = player != null and (
			player.global_position.distance_to(skin_start_pos) > 6.0
			or not player.is_on_floor()
			or player.current_state == PlayerController.MoveState.DODGE_ROLL
		)
		if moved_skin:
			cancel_skin_channel()
			out["skin_interrupted"] = "Skinning interrupted (moved)."
		else:
			skin_remaining -= delta
			if skin_remaining <= 0.0:
				var done_cuid: int = skin_corpse_uid
				var done_mcfg: MobConfig = skin_mob_cfg
				cancel_skin_channel()
				out["completed_skin"] = {
					"corpse_uid": done_cuid,
					"mob_cfg": done_mcfg,
				}

	# Check subterranean fishing wait/bite state machine & movement cancellation.
	if fishing_phase != FishingPhase.NONE and fishing_pool_cfg != null:
		var moved_fish: bool = player != null and (
			player.global_position.distance_to(fishing_start_pos) > 6.0
			or not player.is_on_floor()
			or player.current_state == PlayerController.MoveState.DODGE_ROLL
		)
		if moved_fish:
			cancel_fishing()
			out["fishing_cancelled"] = {"reason": "Fishing cancelled (moved)."}
		else:
			fishing_timer -= delta
			if fishing_phase == FishingPhase.WAITING and fishing_timer <= 0.0:
				fishing_phase = FishingPhase.BITE
				fishing_bite_window_total = FISHING_BITE_WINDOW_SEC + fishing_bite_bonus_sec
				fishing_timer = fishing_bite_window_total
				out["fishing_bite_started"] = {
					"pool_uid": fishing_pool_uid,
					"bobber_pos": fishing_bobber_pos,
					"bite_window": fishing_bite_window_total,
				}
			elif fishing_phase == FishingPhase.BITE and fishing_timer <= 0.0:
				var missed_uid: String = fishing_pool_uid
				cancel_fishing()
				out["fishing_missed"] = {
					"pool_uid": missed_uid,
					"reason": "The fish got away!",
				}

	# Tick brief post-catch fishing reel celebration burst (clears immediately on move/airborne/dodge).
	if fishing_reel_burst_timer > 0.0:
		var burst_moved: bool = player != null and (
			player.global_position.distance_to(fishing_reel_burst_pos) > 5.0
			or not player.is_on_floor()
			or player.current_state == PlayerController.MoveState.DODGE_ROLL
		)
		if burst_moved:
			fishing_reel_burst_timer = 0.0
		else:
			fishing_reel_burst_timer = maxf(0.0, fishing_reel_burst_timer - delta)

	# Check server-authoritative crafting channel progress & interruption (zero ingredients consumed until 100%).
	if craft_recipe_cfg != null:
		var moved_craft: bool = player != null and (
			player.global_position.distance_to(craft_start_pos) > 6.0
			or not player.is_on_floor()
			or player.current_state == PlayerController.MoveState.DODGE_ROLL
		)
		if is_in_combat():
			cancel_craft_channel()
			out["craft_interrupted"] = "Crafting interrupted (entered combat)."
		elif moved_craft:
			cancel_craft_channel()
			out["craft_interrupted"] = "Crafting interrupted (moved)."
		else:
			craft_remaining -= delta
			if craft_remaining <= 0.0:
				var done_rid: String = craft_recipe_id
				cancel_craft_channel()
				out["completed_craft"] = {"recipe_id": done_rid}

	if casting_skill != null:
		cast_remaining -= delta
		if cast_remaining <= 0.0:
			var completed_skill: SkillConfig = casting_skill
			var aim: Vector2 = cast_aim_dir
			casting_skill = null
			cast_slot_index = -1
			cast_mana_spent = 0.0
			cast_remaining = 0.0
			cast_total = 0.0
			if player != null:
				var release_dir: int = (1 if aim.x > 0.0 else -1) if absf(aim.x) > 0.05 else player.facing
				player.lock_attack_facing(release_dir, 0.18)
			out["completed_cast"] = {
				"skill": completed_skill,
				"aim_dir": aim,
			}

	return out


func try_trigger_skill(slot_index: int, aim_dir: Vector2, player: PlayerController) -> Dictionary:
	if player != null and player.is_ghost:
		return {"status": "rejected", "reason": ""}

	if class_config == null or slot_index < 0 or slot_index >= SKILL_SLOT_COUNT:
		return {"status": "rejected", "reason": ""}

	var skill: SkillConfig = class_config.get_skill_in_slot(slot_index)
	if skill == null:
		return {"status": "rejected", "reason": ""}

	if casting_skill != null and not skill.can_cancel_cast:
		return {"status": "rejected", "reason": ""}

	if attack_recovery_timer > 0.0 and not skill.can_cancel_recovery:
		return {"status": "rejected", "reason": ""}

	if cooldowns[slot_index] > 0.0:
		return {"status": "rejected", "reason": ""}

	if not skill.can_use_midair and not player.is_on_floor():
		return {"status": "rejected", "reason": ""}

	if player.current_state == PlayerController.MoveState.MANTLE or player.current_state == PlayerController.MoveState.DODGE_ROLL:
		return {"status": "rejected", "reason": ""}

	var resolved: Dictionary = resolve_skill_stats(skill)
	var cost: float = float(resolved["mana_cost"])
	# Check mana including any refund that would arrive from cancelling an active cast (e.g. Pyroclasm -> Blink).
	var pending_refund: float = cast_mana_spent if (casting_skill != null and skill.can_cancel_cast) else 0.0
	if class_config.uses_mana and (mana + pending_refund) < cost:
		return {"status": "rejected", "reason": "Not enough Mana"}

	# Apply defensive cancel cleanly before spending mana / starting the new skill.
	var cancelled_cast: bool = false
	if casting_skill != null and skill.can_cancel_cast:
		var cancel_res: Dictionary = cancel_active_cast_with_refund()
		cancelled_cast = bool(cancel_res.get("cancelled", false))
	if attack_recovery_timer > 0.0 and skill.can_cancel_recovery:
		attack_recovery_timer = 0.0
	if skill.can_cancel_recovery and player != null:
		player.clear_attack_facing_lock()

	# Using a skill cancels an active gathering, skinning, fishing, or crafting channel cleanly.
	cancel_gather_channel()
	cancel_skin_channel()
	cancel_fishing()
	cancel_craft_channel()
	fishing_reel_burst_timer = 0.0

	if class_config.uses_mana:
		mana = maxf(0.0, mana - cost)
	cooldowns[slot_index] = float(resolved["cooldown"])

	var resolved_aim: Vector2 = aim_dir.normalized() if aim_dir.length_squared() > 0.0001 else Vector2(float(player.facing), 0.0)
	var target_dir: int = (1 if resolved_aim.x > 0.0 else -1) if absf(resolved_aim.x) > 0.05 else player.facing
	if skill.windup_duration > 0.0:
		player.set_facing_direct(target_dir)
	elif skill.can_cancel_recovery:
		# Defensive skills (Shield Block / Blink / Vault / Vanish) snap facing immediately without locking movement turns.
		player.set_facing_direct(target_dir)
	else:
		# Guardrail: Tight active-frame facing lock (0.14s-0.24s cap) so mid-swing taps never flip backward
		# while heavy 2H weapons stay immediately turnable after impact.
		var anim_dur_ref: float = float(resolved.get("anim_duration", 0.22))
		var lock_sec: float = clampf(anim_dur_ref * 0.65, PlayerController.ATTACK_FACING_LOCK_MIN_SEC, PlayerController.ATTACK_FACING_LOCK_MAX_SEC)
		player.lock_attack_facing(target_dir, lock_sec)

	if skill.windup_duration > 0.0:
		casting_skill = skill
		cast_slot_index = slot_index
		cast_mana_spent = cost
		cast_remaining = skill.windup_duration
		cast_total = skill.windup_duration
		cast_aim_dir = resolved_aim
		return {"status": "casting", "skill": skill, "cancelled_cast": cancelled_cast}

	var recov_sec: float = float(resolved.get("recovery", skill.recovery_duration))
	if recov_sec > 0.0:
		attack_recovery_timer = recov_sec
	if skill.grants_bump_immunity:
		grant_bump_immunity(skill.active_duration + skill.bump_immunity_linger_sec)

	return {
		"status": "execute",
		"skill": skill,
		"aim_dir": resolved_aim,
		"cancelled_cast": cancelled_cast,
	}


func activate_shield_block(skill: SkillConfig, facing_dir: int) -> void:
	block_timer = skill.active_duration
	block_facing = 1 if facing_dir >= 0 else -1
	block_damage_reduction = clampf(skill.block_damage_reduction, 0.0, 1.0)
	if skill.grants_bump_immunity:
		grant_bump_immunity(skill.active_duration + skill.bump_immunity_linger_sec)


func can_take_bump_from(mob_uid: int) -> bool:
	return not _bump_grace.has(mob_uid)


func mark_bump_grace(mob_uid: int, grace_sec: float) -> void:
	_bump_grace[mob_uid] = grace_sec


func apply_incoming_damage(
	raw_damage: float,
	source_pos: Vector2,
	player: PlayerController,
	raw_knockback: Vector2
) -> Dictionary:
	if player.is_ghost:
		return {"outcome": "ghost", "damage": 0.0, "absorbed": 0.0, "died": false, "gather_interrupted": false}
	if player.is_dodge_invulnerable:
		return {"outcome": "dodge", "damage": 0.0, "absorbed": 0.0, "died": false, "gather_interrupted": false}

	var interrupted_gather: bool = cancel_gather_channel() or cancel_skin_channel()
	var interrupted_fishing: bool = cancel_fishing()
	var interrupted_craft: bool = cancel_craft_channel()
	fishing_reel_burst_timer = 0.0
	var total_def: float = get_total_defense()

	var dir_to_source: float = source_pos.x - player.global_position.x
	var from_front: bool = absf(dir_to_source) < 12.0 or (dir_to_source > 0.0 and block_facing > 0) or (dir_to_source < 0.0 and block_facing < 0)

	if is_blocking() and from_front:
		var reduced: float = roundf(maxf(0.0, raw_damage - total_def) * (1.0 - block_damage_reduction))
		var abs_blk: float = _absorb_with_shield(reduced)
		var rem_blk: float = reduced - abs_blk
		hp = maxf(1.0 if god_mode else 0.0, hp - rem_blk)
		enter_combat()
		return {"outcome": "block", "damage": rem_blk, "absorbed": abs_blk, "died": (not god_mode and hp <= 0.0), "gather_interrupted": interrupted_gather, "fishing_interrupted": interrupted_fishing, "craft_interrupted": interrupted_craft}

	var mitigated: float = maxf(1.0, roundf(raw_damage - total_def))
	var absorbed: float = _absorb_with_shield(mitigated)
	var hp_damage: float = mitigated - absorbed
	hp = maxf(1.0 if god_mode else 0.0, hp - hp_damage)
	enter_combat()
	# Taking damage breaks Stealth immediately.
	status_effects.break_stealth()

	var push_dir: float = -1.0 if dir_to_source >= 0.0 else 1.0
	var impulse: Vector2 = Vector2(push_dir * absf(raw_knockback.x), raw_knockback.y)
	if impulse.length_squared() > 1.0 and hp_damage > 0.0:
		player.apply_combat_impulse(impulse, true)

	var outcome_str: String = "absorb" if (absorbed > 0.0 and hp_damage <= 0.0) else "hit"
	return {"outcome": outcome_str, "damage": hp_damage, "absorbed": absorbed, "died": (not god_mode and hp <= 0.0), "gather_interrupted": interrupted_gather, "fishing_interrupted": interrupted_fishing, "craft_interrupted": interrupted_craft}


## Applies a ticking hostile DoT (e.g. Shale Scorpion Venom): absorbs with Monk Spirit Barrier first,
## respects God Mode >= 1 clamp, enters combat, and applies no knockback or directional block recoil.
func apply_dot_damage(raw_damage: float, player: PlayerController) -> Dictionary:
	if player == null or player.is_ghost or raw_damage <= 0.0:
		return {"outcome": "ignored", "damage": 0.0, "absorbed": 0.0, "died": false}
	var interrupted_gather: bool = cancel_gather_channel() or cancel_skin_channel()
	var interrupted_fishing: bool = cancel_fishing()
	var interrupted_craft: bool = cancel_craft_channel()
	fishing_reel_burst_timer = 0.0
	var dmg: float = maxf(1.0, roundf(raw_damage))
	var absorbed: float = _absorb_with_shield(dmg)
	var hp_damage: float = dmg - absorbed
	hp = maxf(1.0 if god_mode else 0.0, hp - hp_damage)
	enter_combat()
	if hp_damage > 0.0:
		status_effects.break_stealth()
	var outcome_str: String = "absorb" if (absorbed > 0.0 and hp_damage <= 0.0) else "hit"
	return {
		"outcome": outcome_str,
		"damage": hp_damage,
		"absorbed": absorbed,
		"died": (not god_mode and hp <= 0.0),
		"gather_interrupted": interrupted_gather,
		"fishing_interrupted": interrupted_fishing,
		"craft_interrupted": interrupted_craft,
	}


func _absorb_with_shield(incoming: float) -> float:
	if shield_hp <= 0.0 or incoming <= 0.0:
		return 0.0
	var absorbed: float = minf(shield_hp, incoming)
	shield_hp -= absorbed
	if shield_hp <= 0.0:
		shield_hp = 0.0
		shield_timer = 0.0
	return absorbed


func get_cooldowns_packet() -> Array:
	return [cooldowns[0], cooldowns[1], cooldowns[2], cooldowns[3], cooldowns[4]]

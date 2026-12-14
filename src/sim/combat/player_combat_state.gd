class_name PlayerCombatState
extends RefCounted
## Server-authoritative player combat state (HP, Mana, cooldowns, active Shield Block,
## mobile cast windup, combat timer, passive OOC regen, equipment stat bonuses,
## potion cooldown, and per-mob bump grace timers).

const SKILL_SLOT_COUNT: int = 4
const POTION_COOLDOWN_SEC: float = 3.0

var class_config: ClassConfig = null
var level: int = 1
var hp: float = 140.0
var max_hp: float = 140.0
var mana: float = 0.0
var max_mana: float = 0.0
var combat_timer: float = 0.0
var potion_cooldown: float = 0.0

var equip_bonus_hp: float = 0.0
var equip_bonus_damage: float = 0.0
var equip_bonus_defense: float = 0.0

var cooldowns: Array[float] = [0.0, 0.0, 0.0, 0.0]

# Timed active directional Shield Block (Knight RMB)
var block_timer: float = 0.0
var block_facing: int = 1
var block_damage_reduction: float = 0.90

# Mobile cast windup (e.g., Wizard Pyroclasm 0.40s — player keeps moving/jumping!)
var casting_skill: SkillConfig = null
var cast_remaining: float = 0.0
var cast_total: float = 0.0
var cast_aim_dir: Vector2 = Vector2.RIGHT

# Per-mob bump damage grace timers (mob_uid -> remaining seconds)
var _bump_grace: Dictionary = {}


func configure(cfg: ClassConfig, char_level: int, refill_vitals: bool = true, equip_bonuses: Dictionary = {}) -> void:
	class_config = cfg
	level = maxi(1, char_level)
	if not equip_bonuses.is_empty():
		equip_bonus_hp = float(equip_bonuses.get("hp", 0.0))
		equip_bonus_damage = float(equip_bonuses.get("damage", 0.0))
		equip_bonus_defense = float(equip_bonuses.get("defense", 0.0))
	_recompute_max_vitals(refill_vitals)
	if refill_vitals:
		clear_transient_combat()


func apply_equipment_bonuses(bonuses: Dictionary) -> void:
	var old_max_hp: float = max_hp
	equip_bonus_hp = float(bonuses.get("hp", 0.0))
	equip_bonus_damage = float(bonuses.get("damage", 0.0))
	equip_bonus_defense = float(bonuses.get("defense", 0.0))
	_recompute_max_vitals(false)
	if max_hp > old_max_hp:
		hp = minf(max_hp, hp + (max_hp - old_max_hp))
	else:
		hp = minf(hp, max_hp)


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
	hp = maxf(1.0, roundf(max_hp * clampf(hp_ratio, 0.1, 1.0)))
	mana = roundf(max_mana * clampf(mana_ratio, 0.0, 1.0)) if (class_config != null and class_config.uses_mana) else 0.0


func _recompute_max_vitals(refill: bool) -> void:
	if class_config == null:
		return
	max_hp = class_config.get_max_hp_for_level(level) + equip_bonus_hp
	max_mana = class_config.get_max_mana_for_level(level)
	if refill:
		hp = max_hp
		mana = max_mana
	else:
		hp = minf(hp, max_hp)
		mana = minf(mana, max_mana)


func clear_transient_combat() -> void:
	combat_timer = 0.0
	block_timer = 0.0
	casting_skill = null
	cast_remaining = 0.0
	cast_total = 0.0
	_bump_grace.clear()
	for i: int in range(SKILL_SLOT_COUNT):
		cooldowns[i] = 0.0


func is_in_combat() -> bool:
	return combat_timer > 0.0


func is_blocking() -> bool:
	return block_timer > 0.0


func get_cast_progress() -> float:
	if casting_skill == null or cast_total <= 0.001:
		return 0.0
	return clampf(1.0 - (cast_remaining / cast_total), 0.0, 1.0)


func enter_combat() -> void:
	var timeout: float = class_config.combat_timeout_sec if class_config != null else 5.0
	combat_timer = maxf(combat_timer, timeout)


## Single talent-ready stat resolution point (equipment bonus damage + future talent modifiers).
func resolve_skill_stats(skill: SkillConfig) -> Dictionary:
	var dmg: float = skill.base_damage + (equip_bonus_damage if skill.base_damage > 0.0 else 0.0)
	return {
		"damage": dmg,
		"cooldown": skill.cooldown,
		"mana_cost": skill.mana_cost,
		"stagger": skill.stagger_duration,
		"knockback": skill.knockback,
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


func tick(delta: float, player: PlayerController) -> Dictionary:
	for i: int in range(SKILL_SLOT_COUNT):
		if cooldowns[i] > 0.0:
			cooldowns[i] = maxf(0.0, cooldowns[i] - delta)

	if potion_cooldown > 0.0:
		potion_cooldown = maxf(0.0, potion_cooldown - delta)

	if block_timer > 0.0:
		block_timer = maxf(0.0, block_timer - delta)

	if player != null and player.is_ghost:
		combat_timer = 0.0
		player.in_combat = false
		casting_skill = null
		cast_remaining = 0.0
		cast_total = 0.0
		return {}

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
				hp = minf(max_hp, hp + class_config.ooc_hp_regen_per_sec * delta)
			if class_config.uses_mana and mana < max_mana:
				mana = minf(max_mana, mana + class_config.ooc_mana_regen_per_sec * delta)
		elif class_config.uses_mana and mana < max_mana and class_config.in_combat_mana_regen_per_sec > 0.0:
			mana = minf(max_mana, mana + class_config.in_combat_mana_regen_per_sec * delta)

	if player != null:
		player.in_combat = is_in_combat()

	if casting_skill != null:
		cast_remaining -= delta
		if cast_remaining <= 0.0:
			var completed_skill: SkillConfig = casting_skill
			var aim: Vector2 = cast_aim_dir
			casting_skill = null
			cast_remaining = 0.0
			cast_total = 0.0
			return {
				"skill": completed_skill,
				"aim_dir": aim,
			}

	return {}


func try_trigger_skill(slot_index: int, aim_dir: Vector2, player: PlayerController) -> Dictionary:
	if player != null and player.is_ghost:
		return {"status": "rejected", "reason": ""}

	if class_config == null or slot_index < 0 or slot_index >= SKILL_SLOT_COUNT:
		return {"status": "rejected", "reason": ""}

	var skill: SkillConfig = class_config.get_skill_in_slot(slot_index)
	if skill == null:
		return {"status": "rejected", "reason": ""}

	if casting_skill != null:
		return {"status": "rejected", "reason": ""}

	if cooldowns[slot_index] > 0.0:
		return {"status": "rejected", "reason": ""}

	if not skill.can_use_midair and not player.is_on_floor():
		return {"status": "rejected", "reason": ""}

	if player.current_state == PlayerController.MoveState.MANTLE or player.current_state == PlayerController.MoveState.DODGE_ROLL:
		return {"status": "rejected", "reason": ""}

	var resolved: Dictionary = resolve_skill_stats(skill)
	var cost: float = float(resolved["mana_cost"])
	if class_config.uses_mana and mana < cost:
		return {"status": "rejected", "reason": "Not enough Mana"}

	if class_config.uses_mana:
		mana = maxf(0.0, mana - cost)
	cooldowns[slot_index] = float(resolved["cooldown"])

	var resolved_aim: Vector2 = aim_dir.normalized() if aim_dir.length_squared() > 0.0001 else Vector2(float(player.facing), 0.0)
	if absf(resolved_aim.x) > 0.05:
		player.set_facing_direct(1 if resolved_aim.x > 0.0 else -1)

	if skill.windup_duration > 0.0:
		casting_skill = skill
		cast_remaining = skill.windup_duration
		cast_total = skill.windup_duration
		cast_aim_dir = resolved_aim
		return {"status": "casting", "skill": skill}

	return {
		"status": "execute",
		"skill": skill,
		"aim_dir": resolved_aim,
	}


func activate_shield_block(skill: SkillConfig, facing_dir: int) -> void:
	block_timer = skill.active_duration
	block_facing = 1 if facing_dir >= 0 else -1
	block_damage_reduction = clampf(skill.block_damage_reduction, 0.0, 1.0)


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
		return {"outcome": "ghost", "damage": 0.0, "died": false}
	if player.is_dodge_invulnerable:
		return {"outcome": "dodge", "damage": 0.0, "died": false}

	var dir_to_source: float = source_pos.x - player.global_position.x
	var from_front: bool = absf(dir_to_source) < 12.0 or (dir_to_source > 0.0 and block_facing > 0) or (dir_to_source < 0.0 and block_facing < 0)

	if is_blocking() and from_front:
		var reduced: float = roundf(maxf(0.0, raw_damage - equip_bonus_defense) * (1.0 - block_damage_reduction))
		hp = maxf(0.0, hp - reduced)
		enter_combat()
		return {"outcome": "block", "damage": reduced, "died": hp <= 0.0}

	var mitigated: float = maxf(1.0, roundf(raw_damage - equip_bonus_defense))
	hp = maxf(0.0, hp - mitigated)
	enter_combat()

	var push_dir: float = -1.0 if dir_to_source >= 0.0 else 1.0
	var impulse: Vector2 = Vector2(push_dir * absf(raw_knockback.x), raw_knockback.y)
	if impulse.length_squared() > 1.0:
		player.apply_combat_impulse(impulse, true)

	return {"outcome": "hit", "damage": mitigated, "died": hp <= 0.0}


func get_cooldowns_packet() -> Array:
	return [cooldowns[0], cooldowns[1], cooldowns[2], cooldowns[3]]

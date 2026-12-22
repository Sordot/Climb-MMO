class_name StatusEffectContainer
extends RefCounted
## Server-authoritative active status effect tracker shared by PlayerCombatState and EnemyController.
## Keys DOT/HOT instances by (effect_id, source_peer_id) so multiple party members never overwrite
## each other's ticks, while keeping Armor Shred / Vulnerability non-stacking via max().

class ActiveStatus extends RefCounted:
	var key: String = ""
	var config: StatusEffectConfig = null
	var source_peer_id: int = 0
	var remaining_sec: float = 0.0
	var duration_sec: float = 1.0
	var tick_accum: float = 0.0
	var stacks: int = 1
	var tick_damage_scaled: float = 0.0
	var tick_heal_scaled: float = 0.0

## key -> ActiveStatus
var _active: Dictionary = {}


func clear() -> void:
	_active.clear()


## Clears transient combat effects (DoTs, HoTs, Stealth, debuffs, Well-Fed meals) on death/Ghost
## while preserving long-duration Maintenance Kit buffs through corpse runs.
func clear_combat_effects_preserve_kits() -> void:
	var to_remove: Array[String] = []
	for key_val: Variant in _active.keys():
		var k: String = str(key_val)
		var inst: ActiveStatus = _active[k] as ActiveStatus
		if inst == null or inst.config == null or not inst.config.is_maintenance_kit:
			to_remove.append(k)
	for k: String in to_remove:
		_active.erase(k)


## Removes hostile DOT effects cleanly (e.g. when retreating into a Central Safe Hub).
func clear_hostile_dots() -> void:
	var to_remove: Array[String] = []
	for key_val: Variant in _active.keys():
		var k: String = str(key_val)
		var inst: ActiveStatus = _active[k] as ActiveStatus
		if inst != null and inst.config != null and inst.config.category == StatusEffectConfig.Category.DOT:
			to_remove.append(k)
	for k: String in to_remove:
		_active.erase(k)


func apply_effect(
	cfg: StatusEffectConfig,
	source_peer_id: int = 0,
	is_boss: bool = false,
	power_mult: float = 1.0
) -> void:
	if cfg == null or cfg.effect_id.is_empty():
		return

	# Guardrail (Slice 0.21): Strictly max 1 active Maintenance Kit buff — applying a new kit overwrites the previous one cleanly.
	if cfg.is_maintenance_kit:
		var prev_kits: Array[String] = []
		for key_val: Variant in _active.keys():
			var k: String = str(key_val)
			var existing_k: ActiveStatus = _active[k] as ActiveStatus
			if existing_k != null and existing_k.config != null and existing_k.config.is_maintenance_kit and existing_k.config.effect_id != cfg.effect_id:
				prev_kits.append(k)
		for k: String in prev_kits:
			_active.erase(k)

	# Guardrail (Slice 0.22): Strictly max 1 active Well-Fed meal buff — eating a new meal overwrites older Well-Fed cleanly without touching Kits.
	if cfg.is_well_fed:
		var prev_wf: Array[String] = []
		for key_val: Variant in _active.keys():
			var k: String = str(key_val)
			var existing_wf: ActiveStatus = _active[k] as ActiveStatus
			if existing_wf != null and existing_wf.config != null and existing_wf.config.is_well_fed and existing_wf.config.effect_id != cfg.effect_id:
				prev_wf.append(k)
		for k: String in prev_wf:
			_active.erase(k)

	# Guardrail (Slice 0.22): Strictly max 1 active First Aid Triage HoT on self.
	if cfg.is_triage_hot:
		var prev_tr: Array[String] = []
		for key_val: Variant in _active.keys():
			var k: String = str(key_val)
			var existing_tr: ActiveStatus = _active[k] as ActiveStatus
			if existing_tr != null and existing_tr.config != null and existing_tr.config.is_triage_hot and existing_tr.config.effect_id != cfg.effect_id:
				prev_tr.append(k)
		for k: String in prev_tr:
			_active.erase(k)

	var eff_dur: float = cfg.duration_sec * (cfg.boss_duration_multiplier if is_boss else 1.0)
	if eff_dur <= 0.01:
		return

	var key: String = _make_key(cfg, source_peer_id)
	var scaled_dmg: float = roundf(cfg.tick_damage * power_mult) if cfg.tick_damage > 0.0 else 0.0
	var scaled_heal: float = roundf(cfg.tick_heal * power_mult) if cfg.tick_heal > 0.0 else 0.0

	if _active.has(key):
		var existing: ActiveStatus = _active[key] as ActiveStatus
		match cfg.stack_policy:
			StatusEffectConfig.StackPolicy.STACK_INTENSITY:
				existing.stacks = mini(maxi(1, cfg.max_stacks), existing.stacks + 1)
				existing.remaining_sec = eff_dur
				existing.duration_sec = eff_dur
				existing.tick_damage_scaled = maxf(existing.tick_damage_scaled, scaled_dmg)
				existing.tick_heal_scaled = maxf(existing.tick_heal_scaled, scaled_heal)
			StatusEffectConfig.StackPolicy.KEEP_HIGHEST:
				if scaled_dmg >= existing.tick_damage_scaled and scaled_heal >= existing.tick_heal_scaled:
					existing.tick_damage_scaled = scaled_dmg
					existing.tick_heal_scaled = scaled_heal
					existing.remaining_sec = maxf(existing.remaining_sec, eff_dur)
					existing.duration_sec = maxf(existing.duration_sec, eff_dur)
			_:
				# REFRESH
				existing.remaining_sec = eff_dur
				existing.duration_sec = eff_dur
				existing.tick_damage_scaled = scaled_dmg
				existing.tick_heal_scaled = scaled_heal
		return

	var inst: ActiveStatus = ActiveStatus.new()
	inst.key = key
	inst.config = cfg
	inst.source_peer_id = source_peer_id
	inst.remaining_sec = eff_dur
	inst.duration_sec = eff_dur
	inst.tick_accum = 0.0
	inst.stacks = 1
	inst.tick_damage_scaled = scaled_dmg
	inst.tick_heal_scaled = scaled_heal
	_active[key] = inst


## Steps durations and emits any due DoT / HoT ticks on this physics frame.
func tick(delta: float) -> Array[Dictionary]:
	var due_ticks: Array[Dictionary] = []
	if _active.is_empty():
		return due_ticks

	var expired_keys: Array[String] = []
	for key_val: Variant in _active.keys():
		var k: String = str(key_val)
		var inst: ActiveStatus = _active[k] as ActiveStatus
		inst.remaining_sec -= delta

		if inst.config != null and inst.config.tick_interval_sec > 0.05:
			inst.tick_accum += delta
			while inst.tick_accum >= inst.config.tick_interval_sec:
				inst.tick_accum -= inst.config.tick_interval_sec
				due_ticks.append({
					"config": inst.config,
					"source_peer_id": inst.source_peer_id,
					"damage": inst.tick_damage_scaled * float(inst.stacks),
					"heal": inst.tick_heal_scaled * float(inst.stacks),
				})

		if inst.remaining_sec <= 0.0:
			expired_keys.append(k)

	for k: String in expired_keys:
		_active.erase(k)

	return due_ticks


func has_effect(effect_id: String) -> bool:
	for inst_val: Variant in _active.values():
		var inst: ActiveStatus = inst_val as ActiveStatus
		if inst.config != null and inst.config.effect_id == effect_id:
			return true
	return false


func has_bleed() -> bool:
	for inst_val: Variant in _active.values():
		var inst: ActiveStatus = inst_val as ActiveStatus
		if inst.config != null and inst.config.effect_id.begins_with("bleed_"):
			return true
	return false


func is_rooted() -> bool:
	for inst_val: Variant in _active.values():
		var inst: ActiveStatus = inst_val as ActiveStatus
		if inst.config != null and inst.config.is_root:
			return true
	return false


func is_stealthed() -> bool:
	for inst_val: Variant in _active.values():
		var inst: ActiveStatus = inst_val as ActiveStatus
		if inst.config != null and inst.config.is_stealth:
			return true
	return false


func is_slowed() -> bool:
	return get_move_speed_multiplier() < 0.99


func get_move_speed_multiplier() -> float:
	var mult: float = 1.0
	for inst_val: Variant in _active.values():
		var inst: ActiveStatus = inst_val as ActiveStatus
		if inst.config == null:
			continue
		if inst.config.is_root:
			return 0.0
		mult = minf(mult, inst.config.move_speed_multiplier)
	return mult


## Non-stacking incoming damage multiplier (e.g. Curse of Frailty +20% takes max across all sources).
func get_damage_taken_multiplier() -> float:
	var mult: float = 1.0
	for inst_val: Variant in _active.values():
		var inst: ActiveStatus = inst_val as ActiveStatus
		if inst.config != null and inst.config.damage_taken_multiplier > mult:
			mult = inst.config.damage_taken_multiplier
	return mult


func get_maintenance_kit_bonuses() -> Dictionary:
	for inst_val: Variant in _active.values():
		var inst: ActiveStatus = inst_val as ActiveStatus
		if inst != null and inst.config != null and inst.config.is_maintenance_kit:
			return {
				"effect_id": inst.config.effect_id,
				"display_name": inst.config.display_name,
				"remaining_sec": inst.remaining_sec,
				"melee_damage": inst.config.bonus_melee_damage,
				"ranged_damage": inst.config.bonus_ranged_damage,
				"spell_heal_power": inst.config.bonus_spell_heal_power,
				"defense": inst.config.bonus_defense,
				"max_hp": inst.config.bonus_max_hp,
				"max_mana": inst.config.bonus_max_mana,
			}
	return {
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


func has_active_maintenance_kit() -> bool:
	for inst_val: Variant in _active.values():
		var inst: ActiveStatus = inst_val as ActiveStatus
		if inst != null and inst.config != null and inst.config.is_maintenance_kit:
			return true
	return false


func get_well_fed_bonuses() -> Dictionary:
	for inst_val: Variant in _active.values():
		var inst: ActiveStatus = inst_val as ActiveStatus
		if inst != null and inst.config != null and inst.config.is_well_fed:
			return {
				"effect_id": inst.config.effect_id,
				"display_name": inst.config.display_name,
				"remaining_sec": inst.remaining_sec,
				"max_hp": inst.config.bonus_max_hp,
				"max_mana": inst.config.bonus_max_mana,
				"all_damage": inst.config.bonus_all_damage,
				"ooc_hp_regen": inst.config.bonus_ooc_hp_regen,
			}
	return {
		"effect_id": "",
		"display_name": "",
		"remaining_sec": 0.0,
		"max_hp": 0.0,
		"max_mana": 0.0,
		"all_damage": 0.0,
		"ooc_hp_regen": 0.0,
	}


func has_active_well_fed() -> bool:
	for inst_val: Variant in _active.values():
		var inst: ActiveStatus = inst_val as ActiveStatus
		if inst != null and inst.config != null and inst.config.is_well_fed:
			return true
	return false


## Guardrail: reads stealth opener bonus BEFORE clearing stealth on opening attack.
func consume_stealth_opener_bonus() -> float:
	var bonus: float = 0.0
	var stealth_keys: Array[String] = []
	for key_val: Variant in _active.keys():
		var k: String = str(key_val)
		var inst: ActiveStatus = _active[k] as ActiveStatus
		if inst.config != null and inst.config.is_stealth:
			bonus = maxf(bonus, inst.config.stealth_opener_bonus_pct)
			stealth_keys.append(k)
	for k: String in stealth_keys:
		_active.erase(k)
	return bonus


func break_stealth() -> bool:
	var stealth_keys: Array[String] = []
	for key_val: Variant in _active.keys():
		var k: String = str(key_val)
		var inst: ActiveStatus = _active[k] as ActiveStatus
		if inst.config != null and inst.config.is_stealth:
			stealth_keys.append(k)
	for k: String in stealth_keys:
		_active.erase(k)
	return not stealth_keys.is_empty()


## Exports compact badge packets: Array of [effect_id, remaining_sec, duration_sec, stacks].
## Merges multiple players' identical effect_ids visually while showing longest remaining timer.
func export_packet() -> Array:
	if _active.is_empty():
		return []
	var merged: Dictionary = {}
	for inst_val: Variant in _active.values():
		var inst: ActiveStatus = inst_val as ActiveStatus
		if inst.config == null:
			continue
		var eid: String = inst.config.effect_id
		if not merged.has(eid):
			merged[eid] = [eid, inst.remaining_sec, inst.duration_sec, inst.stacks]
		else:
			var arr: Array = merged[eid] as Array
			arr[1] = maxf(float(arr[1]), inst.remaining_sec)
			arr[2] = maxf(float(arr[2]), inst.duration_sec)
			arr[3] = int(arr[3]) + inst.stacks
	var out: Array = []
	for v: Variant in merged.values():
		out.append(v)
	return out


static func _make_key(cfg: StatusEffectConfig, source_peer_id: int) -> String:
	# Guardrail: key DOT/HOT by (effect_id, source_peer_id) so party members don't overwrite ticks.
	if cfg.category == StatusEffectConfig.Category.DOT or cfg.category == StatusEffectConfig.Category.HOT:
		return "%s:%d" % [cfg.effect_id, source_peer_id]
	return cfg.effect_id

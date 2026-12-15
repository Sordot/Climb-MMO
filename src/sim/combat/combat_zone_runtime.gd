class_name CombatZoneRuntime
extends RefCounted
## Authoritative server-side combat simulation scoped to ONE isolated (floor_id, layer_id) SubViewport.
## Manages wing-only enemy spawns, player skill execution, projectiles, bump damage,
## Arcane Blink terrain/bounds clamping, and scoped combat VFX/floating-text events.

const ENEMY_BODY_SCENE: PackedScene = preload("res://scenes/entities/enemies/enemy_body.tscn")
const BOSS_BODY_SCENE: PackedScene = preload("res://scenes/entities/enemies/boss_body.tscn")
const LAYER_WORLD_SOLID_MASK: int = 1
const BLINK_CLEARANCE_SIZE: Vector2 = Vector2(22.0, 44.0)
const ARENA_SEAL_GRACE_SEC: float = 2.5
const MELEE_BACK_OVERLAP_PX: float = 10.0

const TEXT_STYLE_BASIC: int = 0
const TEXT_STYLE_HEAVY: int = 1
const TEXT_STYLE_BLOCK: int = 2
const TEXT_STYLE_HEAL: int = 3
const TEXT_STYLE_BUMP: int = 4
const TEXT_STYLE_INFO: int = 5

var floor_node: FloorBase = null
var layer_id: String = "hub"
var is_dungeon: bool = false
var arena_sealed: bool = false
var boss_defeated: bool = false
var boss_controller: BossController = null
var enemies: Array[EnemyController] = []
var projectiles: Array[ProjectileBody] = []
var pending_events: Array = []
var pending_kills: Array[Dictionary] = []
var pending_notices: Array[Dictionary] = []

var _next_mob_uid: int = 1
var _next_proj_uid: int = 1
var _ladders: Array[ClimbableLadder] = []
var _seal_grace_timer: float = -1.0


func setup(floor_scene: FloorBase, zone_layer_id: String, dungeon_mode: bool = false) -> void:
	floor_node = floor_scene
	layer_id = zone_layer_id
	is_dungeon = dungeon_mode
	_ladders = floor_node.get_ladders()

	# Strictly keep Central Safe Zone (hub) enemy-free; spawn camps in Combat Wings and Dungeons.
	if layer_id != "hub" or is_dungeon:
		_spawn_wing_camps()


func _spawn_wing_camps() -> void:
	var markers: Array[MobSpawnMarker] = floor_node.get_mob_spawn_markers()
	var container: Node2D = floor_node.get_entities_container()
	for marker: MobSpawnMarker in markers:
		if marker.mob_config == null:
			continue
		var is_boss_mob: bool = marker.mob_config.is_boss
		var enemy: EnemyController = (BOSS_BODY_SCENE.instantiate() if is_boss_mob else ENEMY_BODY_SCENE.instantiate()) as EnemyController
		var uid: int = _next_mob_uid
		_next_mob_uid += 1
		enemy.name = "Enemy_%s_%d" % [marker.mob_config.mob_id, uid]
		enemy.respawn_enabled = not is_dungeon
		container.add_child(enemy)
		enemy.configure(uid, marker.mob_config, marker.global_position)
		enemies.append(enemy)
		if is_boss_mob and enemy is BossController:
			boss_controller = enemy as BossController


func execute_player_skill(
	peer_id: int,
	player: PlayerController,
	combat_state: PlayerCombatState,
	skill: SkillConfig,
	aim_dir: Vector2,
	players_by_peer: Dictionary = {},
	combat_states_by_peer: Dictionary = {},
	party_service: PartyService = null
) -> void:
	var resolved: Dictionary = combat_state.resolve_skill_stats(skill)
	var damage: float = float(resolved["damage"])
	var stagger: float = float(resolved["stagger"])
	var knockback: Vector2 = resolved["knockback"] as Vector2
	var mana_refund: float = float(resolved["mana_refund"])
	var shield_amt: float = float(resolved["shield"])
	var heal_amt: float = float(resolved["heal"])
	var dir_x: int = 1 if aim_dir.x >= 0.0 else -1
	if absf(aim_dir.x) < 0.05:
		dir_x = player.facing

	match skill.delivery_type:
		SkillConfig.DeliveryType.SELF_BUFF_BLOCK:
			combat_state.activate_shield_block(skill, dir_x)
			_queue_rich_event("block_start", player.global_position + Vector2(float(dir_x) * 16.0, -24.0), skill.tint_color, [float(dir_x), skill.active_duration, peer_id, "shield_clang"])

		SkillConfig.DeliveryType.MELEE_ARC:
			var valid_hits: int = _execute_melee_box(peer_id, player, combat_state, skill, dir_x, damage, knockback, stagger)
			# Guardrail: Palm Strike only refunds Mana and grants Chi Empowerment on hitting a valid enemy!
			if valid_hits > 0:
				if mana_refund > 0.0:
					var refunded: float = combat_state.refund_mana(mana_refund)
					if refunded > 0.0:
						_queue_text("+%d MP" % int(roundf(refunded)), player.global_position + Vector2(0.0, -58.0), Color(0.45, 0.78, 1.0, 1.0), TEXT_STYLE_INFO)
				if skill.grants_chi_empowerment:
					combat_state.grant_chi_empowerment()

		SkillConfig.DeliveryType.DASH_MELEE:
			var start_pos: Vector2 = player.global_position
			for step_i: int in range(3):
				var ghost_pos: Vector2 = start_pos + Vector2(float(dir_x) * float(step_i) * 16.0, 0.0)
				_queue_rich_event("afterimage", ghost_pos, skill.tint_color, [float(dir_x), 0.24 - float(step_i) * 0.03, 0])
			var impulse: Vector2 = Vector2(float(dir_x) * skill.dash_impulse.x, skill.dash_impulse.y)
			player.apply_combat_impulse(impulse, true)
			_execute_melee_box(peer_id, player, combat_state, skill, dir_x, damage, knockback, stagger)

		SkillConfig.DeliveryType.PROJECTILE:
			var origin: Vector2 = player.global_position + Vector2(0.0, -26.0) + aim_dir.normalized() * 14.0
			_spawn_player_projectile(peer_id, origin, aim_dir.normalized(), skill, damage, knockback, stagger)
			var cast_sfx: String = "pyroclasm_boom" if skill.skill_id == "wizard_pyroclasm" else "arcane_zap"
			_queue_rich_event("sfx", origin, skill.tint_color, [float(peer_id), 0.0, cast_sfx])

		SkillConfig.DeliveryType.TELEPORT_BLINK:
			_execute_arcane_blink(peer_id, player, aim_dir, skill)

		SkillConfig.DeliveryType.GROUND_AOE:
			_execute_ground_aoe(peer_id, player, combat_state, skill, damage, knockback, stagger)

		SkillConfig.DeliveryType.SHIELD_ALLY:
			_execute_spirit_barrier(peer_id, player, combat_state, skill, shield_amt, players_by_peer, combat_states_by_peer, party_service)

		SkillConfig.DeliveryType.HEAL_PULSE:
			_execute_mending_pulse(peer_id, player, combat_state, skill, heal_amt, players_by_peer, combat_states_by_peer, party_service)


func _execute_melee_box(
	peer_id: int,
	player: PlayerController,
	combat_state: PlayerCombatState,
	skill: SkillConfig,
	dir_x: int,
	damage: float,
	knockback: Vector2,
	stagger: float
) -> int:
	# Forgiving melee origin: overlap back-edge by 10 px across player body center so hugging mobs never slip behind.
	var center: Vector2 = player.global_position + Vector2(float(dir_x) * skill.hitbox_offset.x, skill.hitbox_offset.y)
	var expanded_size: Vector2 = Vector2(skill.hitbox_size.x + MELEE_BACK_OVERLAP_PX, skill.hitbox_size.y)
	var shifted_center: Vector2 = center - Vector2(float(dir_x) * (MELEE_BACK_OVERLAP_PX * 0.5), 0.0)
	var hit_rect: Rect2 = Rect2(shifted_center - expanded_size * 0.5, expanded_size)

	var swing_sfx: String = "monk_palm" if skill.skill_id.begins_with("monk_") else "sword_swing"
	var hit_sfx: String = "heavy_stagger" if skill.is_heavy_hit else ("monk_palm" if skill.skill_id.begins_with("monk_") else "sword_hit")
	_queue_rich_event("melee_arc", center, skill.tint_color, [skill.hitbox_size.x, skill.hitbox_size.y, dir_x, 1 if skill.is_heavy_hit else 0, peer_id, swing_sfx])

	var valid_hits: int = 0
	for enemy: EnemyController in enemies:
		if not is_instance_valid(enemy) or not enemy.is_alive():
			continue
		if hit_rect.intersects(enemy.get_world_aabb()):
			if _apply_player_hit_to_enemy(peer_id, player, combat_state, enemy, damage, knockback, stagger, skill.slow_multiplier, skill.slow_duration, skill.is_heavy_hit, hit_sfx, skill.knockback_hitstun_sec):
				valid_hits += 1
	return valid_hits


func _execute_spirit_barrier(
	caster_peer_id: int,
	caster_player: PlayerController,
	caster_cstate: PlayerCombatState,
	skill: SkillConfig,
	base_shield: float,
	players_by_peer: Dictionary,
	combat_states_by_peer: Dictionary,
	party_service: PartyService
) -> void:
	var empower_mult: float = caster_cstate.consume_chi_empowerment()
	var final_shield: float = roundf(base_shield * empower_mult)

	# Smart-target lowest-HP party ally within ally_range (or self if solo / no injured ally).
	var target_player: PlayerController = caster_player
	var target_cstate: PlayerCombatState = caster_cstate
	var best_ratio: float = caster_cstate.hp / maxf(1.0, caster_cstate.max_hp)

	var party_members: Array[int] = party_service.get_party_members(caster_peer_id) if party_service != null else []
	for member_id: int in party_members:
		if member_id == caster_peer_id:
			continue
		var ally: PlayerController = players_by_peer.get(member_id, null) as PlayerController
		var ally_cs: PlayerCombatState = combat_states_by_peer.get(member_id, null) as PlayerCombatState
		if not is_instance_valid(ally) or ally.is_ghost or ally_cs == null:
			continue
		if caster_player.global_position.distance_to(ally.global_position) > skill.ally_range:
			continue
		var ratio: float = ally_cs.hp / maxf(1.0, ally_cs.max_hp)
		if ratio < best_ratio or (ratio <= best_ratio and ally_cs.is_in_combat() and not caster_cstate.is_in_combat()):
			best_ratio = ratio
			target_player = ally
			target_cstate = ally_cs

	var applied_shield: float = target_cstate.apply_shield(final_shield, skill.shield_duration)
	if target_cstate.is_in_combat():
		caster_cstate.enter_combat()

	var tag: String = "+%d SHIELD!" % int(applied_shield) if empower_mult > 1.0 else "+%d SHIELD" % int(applied_shield)
	var caster_center: Vector2 = caster_player.global_position + Vector2(0.0, -24.0)
	var target_center: Vector2 = target_player.global_position + Vector2(0.0, -24.0)
	if target_player != caster_player:
		_queue_rich_event("tether", caster_center, Color(0.45, 0.94, 1.0, 1.0), [target_center.x, target_center.y, caster_peer_id, ""])
	_queue_rich_event("aoe_ring", target_center, skill.tint_color, [36.0, 0.30, caster_peer_id, "barrier_chime"])
	_queue_text(tag, target_player.global_position + Vector2(0.0, -64.0), Color(0.45, 0.94, 1.0, 1.0), TEXT_STYLE_BLOCK)


func _execute_mending_pulse(
	caster_peer_id: int,
	caster_player: PlayerController,
	caster_cstate: PlayerCombatState,
	skill: SkillConfig,
	base_heal: float,
	players_by_peer: Dictionary,
	combat_states_by_peer: Dictionary,
	party_service: PartyService
) -> void:
	var empower_mult: float = caster_cstate.consume_chi_empowerment()
	var final_heal: float = roundf(base_heal * empower_mult)
	var center: Vector2 = caster_player.global_position + Vector2(0.0, -24.0)
	_queue_rich_event("aoe_ring", center, skill.tint_color, [skill.ally_range * 0.55, 0.32, caster_peer_id, "heal_chime"])

	var party_members: Array[int] = party_service.get_party_members(caster_peer_id) if party_service != null else []
	var targets: Array[int] = [caster_peer_id]
	for member_id: int in party_members:
		if not targets.has(member_id):
			targets.append(member_id)

	var any_target_in_combat: bool = false
	for target_id: int in targets:
		var ally: PlayerController = players_by_peer.get(target_id, null) as PlayerController
		var ally_cs: PlayerCombatState = combat_states_by_peer.get(target_id, null) as PlayerCombatState
		if not is_instance_valid(ally) or ally.is_ghost or ally_cs == null:
			continue
		if target_id != caster_peer_id and caster_player.global_position.distance_to(ally.global_position) > skill.ally_range:
			continue
		if ally_cs.is_in_combat():
			any_target_in_combat = true
		var healed: float = ally_cs.apply_heal(final_heal)
		var label: String = "+%d HP" % int(roundf(healed)) if healed > 0.0 else "FULL HP"
		if target_id != caster_peer_id:
			var ally_center: Vector2 = ally.global_position + Vector2(0.0, -24.0)
			_queue_rich_event("tether", center, Color(0.36, 0.98, 0.56, 1.0), [ally_center.x, ally_center.y, caster_peer_id, ""])
			_queue_rich_event("aoe_ring", ally_center, Color(0.36, 0.98, 0.56, 1.0), [28.0, 0.24, caster_peer_id, ""])
		_queue_text(label, ally.global_position + Vector2(0.0, -60.0), Color(0.36, 0.98, 0.54, 1.0), TEXT_STYLE_HEAL)

	if any_target_in_combat:
		caster_cstate.enter_combat()


func _execute_ground_aoe(
	peer_id: int,
	player: PlayerController,
	combat_state: PlayerCombatState,
	skill: SkillConfig,
	damage: float,
	knockback: Vector2,
	stagger: float
) -> void:
	var center: Vector2 = player.global_position + Vector2(0.0, -24.0)
	_queue_rich_event("aoe_ring", center, skill.tint_color, [skill.aoe_radius, 0.30, peer_id, "frost_crackle"])

	for enemy: EnemyController in enemies:
		if not is_instance_valid(enemy) or not enemy.is_alive():
			continue
		var enemy_center: Vector2 = enemy.get_world_aabb().get_center()
		if center.distance_to(enemy_center) <= skill.aoe_radius + 16.0:
			_apply_player_hit_to_enemy(peer_id, player, combat_state, enemy, damage, knockback, stagger, skill.slow_multiplier, skill.slow_duration, skill.is_heavy_hit, "frost_crackle", skill.knockback_hitstun_sec)


func _execute_arcane_blink(peer_id: int, player: PlayerController, aim_dir: Vector2, skill: SkillConfig) -> void:
	var start_pos: Vector2 = player.global_position
	var dir: Vector2 = aim_dir.normalized() if aim_dir.length_squared() > 0.001 else Vector2(float(player.facing), 0.0)
	var bounds: Vector2 = floor_node.get_horizontal_bounds()
	var space_state: PhysicsDirectSpaceState2D = floor_node.get_world_2d().direct_space_state

	var shape: RectangleShape2D = RectangleShape2D.new()
	shape.size = BLINK_CLEARANCE_SIZE
	var params: PhysicsShapeQueryParameters2D = PhysicsShapeQueryParameters2D.new()
	params.shape = shape
	params.collision_mask = LAYER_WORLD_SOLID_MASK
	params.exclude = [player.get_rid()]

	var steps: int = 10
	var best_pos: Vector2 = start_pos
	for i: int in range(1, steps + 1):
		var frac: float = float(i) / float(steps)
		var candidate: Vector2 = start_pos + dir * (skill.blink_distance * frac)
		candidate.x = clampf(candidate.x, bounds.x, bounds.y)
		candidate.y = clampf(candidate.y, -420.0, 0.0)
		params.transform = Transform2D(0.0, candidate + Vector2(0.0, -24.0))
		var hits: Array[Dictionary] = space_state.intersect_shape(params, 1)
		if hits.is_empty():
			best_pos = candidate
		else:
			break

	for ghost_i: int in range(3):
		var frac: float = float(ghost_i) / 3.0
		var ghost_pos: Vector2 = start_pos.lerp(best_pos, frac)
		_queue_rich_event("afterimage", ghost_pos, skill.tint_color, [float(player.facing), 0.24 - float(ghost_i) * 0.03, 0])

	player.apply_combat_teleport(best_pos)
	_queue_rich_event("blink_flash", start_pos + Vector2(0.0, -24.0), skill.tint_color, [18.0, 0.22, peer_id, "blink_whoosh"])
	_queue_rich_event("blink_flash", best_pos + Vector2(0.0, -24.0), skill.tint_color, [24.0, 0.26, peer_id, ""])


func _spawn_player_projectile(
	peer_id: int,
	origin: Vector2,
	dir: Vector2,
	skill: SkillConfig,
	damage: float,
	knockback: Vector2,
	stagger: float
) -> void:
	var proj: ProjectileBody = ProjectileBody.new()
	proj.proj_uid = _next_proj_uid
	_next_proj_uid += 1
	proj.owner_peer_id = peer_id
	proj.is_enemy = false
	proj.is_ground_wave = false
	proj.position = origin
	proj.velocity = dir * skill.projectile_speed
	proj.radius = skill.projectile_radius
	proj.hitbox_half_size = Vector2(skill.projectile_radius, skill.projectile_radius)
	proj.max_travel = skill.projectile_range
	proj.damage = damage
	proj.knockback = knockback
	proj.knockback_hitstun_sec = skill.knockback_hitstun_sec
	proj.stagger_duration = stagger
	proj.splash_radius = skill.splash_radius
	proj.is_heavy = skill.is_heavy_hit
	proj.skill_id = skill.skill_id
	proj.tint_color = skill.tint_color
	projectiles.append(proj)


func _spawn_enemy_ground_wave(enemy: EnemyController, origin: Vector2, facing_dir: int) -> void:
	var proj: ProjectileBody = ProjectileBody.new()
	proj.proj_uid = _next_proj_uid
	_next_proj_uid += 1
	proj.owner_mob_uid = enemy.mob_uid
	proj.is_enemy = true
	proj.is_ground_wave = true
	proj.position = origin
	var spd: float = enemy.config.shockwave_speed if enemy.config.is_boss else enemy.config.attack_speed
	var dmg: float = enemy.config.shockwave_damage if enemy.config.is_boss else enemy.config.attack_damage
	proj.velocity = Vector2(float(facing_dir) * spd, 0.0)
	proj.radius = 7.0
	proj.hitbox_half_size = Vector2(15.0, 7.0)
	proj.max_travel = enemy.config.attack_range_travel
	proj.damage = dmg
	proj.knockback = enemy.config.attack_knockback
	proj.tint_color = Color(0.98, 0.62, 0.16, 1.0)
	projectiles.append(proj)


func dev_damage_boss_half(attacker_peer_id: int, attacker_pos: Vector2, combat_state: PlayerCombatState) -> bool:
	if not is_instance_valid(boss_controller) or not boss_controller.is_alive():
		return false
	var dmg: float = ceilf(boss_controller.max_hp * 0.5)
	if combat_state != null:
		combat_state.enter_combat()
	var res: Dictionary = boss_controller.apply_hit(dmg, Vector2.ZERO, 0.0, 1.0, 0.0, attacker_peer_id, attacker_pos)
	var text_pos: Vector2 = boss_controller.global_position + Vector2(0.0, -boss_controller.config.collider_size.y - 16.0)
	_queue_text("-%d (DEV)" % int(dmg), text_pos, Color(1.0, 0.72, 0.24, 1.0))
	if bool(res.get("killed", false)):
		_on_boss_killed()
		pending_kills.append({
			"mob_config": boss_controller.config,
			"death_pos": boss_controller.global_position,
			"damage_by_peer": boss_controller.damage_by_peer.duplicate(),
			"is_boss": true,
		})
	return true


## Steps all enemies, boss encounter seal/wipe logic, projectiles, and bump-damage checks.
## Returns Array[int] of peer_ids who dropped to <= 0 HP on this tick.
func step_runtime(delta: float, players_by_peer: Dictionary, combat_states_by_peer: Dictionary) -> Array[int]:
	var defeated_peers: Array[int] = []

	# 1. Step enemies and handle enemy/boss attack actions.
	for enemy: EnemyController in enemies:
		if not is_instance_valid(enemy):
			continue
		var action: Dictionary = enemy.step_ai(delta, players_by_peer, _ladders)
		if action.is_empty():
			continue
		var action_type: String = str(action.get("type", ""))
		if action_type == "spawn_ground_shockwave":
			_spawn_enemy_ground_wave(enemy, action["origin"] as Vector2, int(action["facing"]))
		elif action_type == "charge_hitbox":
			var rect: Rect2 = action["rect"] as Rect2
			var hit_peers: Dictionary = action["hit_peers"] as Dictionary
			_check_enemy_attack_rect(enemy, rect, hit_peers, players_by_peer, combat_states_by_peer, defeated_peers)
		elif action_type == "boss_phase_2":
			_handle_boss_phase_2(enemy as BossController)
		elif action_type == "cavern_tremor":
			_execute_cavern_tremor(enemy as BossController, players_by_peer, combat_states_by_peer, defeated_peers)

	# 2. Step projectiles & ground shockwaves.
	_step_projectiles(delta, players_by_peer, combat_states_by_peer, defeated_peers)

	# 3. Light bump contact damage with per-mob grace timers.
	_step_bump_damage(players_by_peer, combat_states_by_peer, defeated_peers)

	# 4. Dungeon Boss Arena Seal (2.5s grace + gentle nudge) & Full Party Wipe Reset.
	if is_dungeon and is_instance_valid(boss_controller) and boss_controller.is_alive():
		_step_boss_arena_lifecycle(delta, players_by_peer, defeated_peers)

	return defeated_peers


func _handle_boss_phase_2(boss: BossController) -> void:
	if boss == null:
		return
	_queue_rich_event("aoe_ring", boss.global_position + Vector2(0.0, -24.0), Color(0.86, 0.32, 1.0, 1.0), [150.0, 0.48, 0, "boss_roar"])
	_queue_rich_event("tremor_hit", boss.global_position + Vector2(0.0, -24.0), Color(0.86, 0.32, 1.0, 1.0), [0.42, 0.0, 0, ""])
	_queue_text("PHASE 2 — ENRAGED!", boss.global_position + Vector2(0.0, -76.0), Color(0.96, 0.36, 1.0, 1.0), TEXT_STYLE_HEAVY)
	pending_notices.append({"message": "Stoneback Matriarch enters Phase 2! Cave Spider add spawned!", "is_error": true})

	if boss.config != null and boss.config.phase_2_add_mob != null:
		var add: EnemyController = ENEMY_BODY_SCENE.instantiate() as EnemyController
		var uid: int = _next_mob_uid
		_next_mob_uid += 1
		add.name = "BossAdd_%d" % uid
		add.respawn_enabled = false
		add.is_boss_add = true
		floor_node.get_entities_container().add_child(add)
		var spawn_x: float = clampf(boss.home_position.x - 160.0, floor_node.arena_barrier_x + 72.0, floor_node.max_bound_x - 64.0)
		add.configure(uid, boss.config.phase_2_add_mob, Vector2(spawn_x, 0.0))
		enemies.append(add)


func _execute_cavern_tremor(
	boss: BossController,
	players_by_peer: Dictionary,
	combat_states_by_peer: Dictionary,
	defeated_peers: Array[int]
) -> void:
	if boss == null or boss.config == null:
		return
	var arena_center: Vector2 = Vector2((floor_node.arena_barrier_x + floor_node.max_bound_x) * 0.5, -24.0)
	_queue_rich_event("aoe_ring", arena_center, Color(0.95, 0.34, 0.65, 1.0), [360.0, 0.48, 0, "boss_roar"])
	_queue_rich_event("tremor_hit", arena_center, Color(0.95, 0.34, 0.65, 1.0), [0.55, 0.0, 0, ""])
	_queue_text("CAVERN TREMOR!", boss.global_position + Vector2(0.0, -72.0), Color(1.0, 0.38, 0.52, 1.0), TEXT_STYLE_HEAVY)

	for peer_val: Variant in players_by_peer.keys():
		var peer_id: int = int(peer_val)
		var player: PlayerController = players_by_peer[peer_id] as PlayerController
		var cstate: PlayerCombatState = combat_states_by_peer.get(peer_id, null) as PlayerCombatState
		if not is_instance_valid(player) or player.is_ghost or cstate == null:
			continue
		if player.global_position.x < floor_node.arena_barrier_x - 32.0:
			continue
		# Unavoidable arena-wide damage (absorbed by Monk Spirit Barrier & healed by Mending Pulse).
		_apply_enemy_hit_to_player(peer_id, player, cstate, boss.config.tremor_damage, boss.global_position, Vector2(80.0, -60.0), defeated_peers, null, true, false)


func _step_boss_arena_lifecycle(delta: float, players_by_peer: Dictionary, defeated_peers: Array[int]) -> void:
	if boss_controller.is_engaged:
		# Count remaining living (non-ghost, non-defeated) players inside this dungeon instance.
		var alive_count: int = 0
		for peer_val: Variant in players_by_peer.keys():
			var pid: int = int(peer_val)
			if defeated_peers.has(pid):
				continue
			var p: PlayerController = players_by_peer[pid] as PlayerController
			if is_instance_valid(p) and not p.is_ghost:
				alive_count += 1

		if alive_count == 0:
			_reset_boss_encounter_on_wipe()
			return

		if not arena_sealed:
			if _seal_grace_timer < 0.0:
				_seal_grace_timer = ARENA_SEAL_GRACE_SEC
				pending_notices.append({"message": "Stoneback Matriarch engaged! Arena sealing in 2.5s...", "is_error": true})
			else:
				_seal_grace_timer -= delta
				if _seal_grace_timer <= 0.0:
					_seal_arena_and_nudge_party(players_by_peer)


func _seal_arena_and_nudge_party(players_by_peer: Dictionary) -> void:
	arena_sealed = true
	_seal_grace_timer = -1.0
	floor_node.set_arena_sealed(true)
	pending_notices.append({"message": "Arena Seal Barrier locked!", "is_error": true})

	# Gently nudge any trailing living party members just outside the barrier cleanly into the arena.
	var bx: float = floor_node.arena_barrier_x
	for p_val: Variant in players_by_peer.values():
		var p: PlayerController = p_val as PlayerController
		if not is_instance_valid(p) or p.is_ghost:
			continue
		if p.global_position.x >= bx - 220.0 and p.global_position.x <= bx + 28.0:
			p.apply_combat_teleport(Vector2(bx + 56.0, minf(p.global_position.y, 0.0)))


func _reset_boss_encounter_on_wipe() -> void:
	arena_sealed = false
	_seal_grace_timer = -1.0
	floor_node.set_arena_sealed(false)
	boss_controller.reset_encounter()

	# Despawn any Phase 2 Spider adds cleanly.
	var kept: Array[EnemyController] = []
	for e: EnemyController in enemies:
		if is_instance_valid(e) and e.is_boss_add:
			e.queue_free()
		elif is_instance_valid(e):
			kept.append(e)
	enemies = kept
	pending_notices.append({"message": "Party wiped! Stoneback Matriarch reset and Arena Seal opened.", "is_error": true})


func _on_boss_killed() -> void:
	boss_defeated = true
	arena_sealed = false
	_seal_grace_timer = -1.0
	floor_node.set_arena_sealed(false)
	floor_node.set_boss_defeated(true)
	# Despawn lingering Phase 2 adds on boss death.
	var kept: Array[EnemyController] = []
	for e: EnemyController in enemies:
		if is_instance_valid(e) and e.is_boss_add:
			e.queue_free()
		elif is_instance_valid(e):
			kept.append(e)
	enemies = kept


func _check_enemy_attack_rect(
	enemy: EnemyController,
	rect: Rect2,
	hit_peers: Dictionary,
	players_by_peer: Dictionary,
	combat_states_by_peer: Dictionary,
	defeated_peers: Array[int]
) -> void:
	for peer_val: Variant in players_by_peer.keys():
		var peer_id: int = int(peer_val)
		if hit_peers.has(peer_id):
			continue
		var player: PlayerController = players_by_peer[peer_id] as PlayerController
		var cstate: PlayerCombatState = combat_states_by_peer.get(peer_id, null) as PlayerCombatState
		if not is_instance_valid(player) or player.is_ghost or cstate == null:
			continue
		if rect.intersects(_get_player_aabb(player)):
			hit_peers[peer_id] = true
			_apply_enemy_hit_to_player(
				peer_id,
				player,
				cstate,
				enemy.config.attack_damage,
				enemy.global_position,
				enemy.config.attack_knockback,
				defeated_peers,
				enemy,
				true,
				false
			)


func _step_projectiles(
	delta: float,
	players_by_peer: Dictionary,
	combat_states_by_peer: Dictionary,
	defeated_peers: Array[int]
) -> void:
	var space_state: PhysicsDirectSpaceState2D = floor_node.get_world_2d().direct_space_state
	var alive_list: Array[ProjectileBody] = []

	for proj: ProjectileBody in projectiles:
		if not proj.alive:
			continue

		var step_vec: Vector2 = proj.velocity * delta
		var next_pos: Vector2 = proj.position + step_vec

		# Solid terrain wall collision ray.
		var ray: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(proj.position, next_pos, LAYER_WORLD_SOLID_MASK)
		var wall_hit: Dictionary = space_state.intersect_ray(ray)
		if not wall_hit.is_empty():
			proj.position = wall_hit["position"] as Vector2
			if not proj.is_enemy and proj.splash_radius > 0.0:
				_trigger_projectile_splash(proj, players_by_peer, combat_states_by_peer)
			proj.alive = false
			continue

		proj.position = next_pos
		proj.traveled += step_vec.length()
		if proj.traveled >= proj.max_travel:
			proj.alive = false
			continue

		var proj_rect: Rect2 = Rect2(proj.position - proj.hitbox_half_size, proj.hitbox_half_size * 2.0)

		if proj.is_enemy:
			for peer_val: Variant in players_by_peer.keys():
				var peer_id: int = int(peer_val)
				if proj.hit_targets.has(peer_id):
					continue
				var player: PlayerController = players_by_peer[peer_id] as PlayerController
				var cstate: PlayerCombatState = combat_states_by_peer.get(peer_id, null) as PlayerCombatState
				if not is_instance_valid(player) or player.is_ghost or cstate == null:
					continue
				if proj_rect.intersects(_get_player_aabb(player)):
					proj.hit_targets[peer_id] = true
					_apply_enemy_hit_to_player(peer_id, player, cstate, proj.damage, proj.position, proj.knockback, defeated_peers, null, proj.is_ground_wave, false)
					if not proj.is_ground_wave:
						proj.alive = false
						break
		else:
			var owner_player: PlayerController = players_by_peer.get(proj.owner_peer_id, null) as PlayerController
			var owner_cstate: PlayerCombatState = combat_states_by_peer.get(proj.owner_peer_id, null) as PlayerCombatState
			for enemy: EnemyController in enemies:
				if not is_instance_valid(enemy) or not enemy.is_alive():
					continue
				if proj_rect.intersects(enemy.get_world_aabb()):
					if proj.splash_radius > 0.0:
						_trigger_projectile_splash(proj, players_by_peer, combat_states_by_peer)
					elif owner_player != null and owner_cstate != null:
						_queue_rich_event("aoe_ring", proj.position, proj.tint_color, [18.0, 0.16, proj.owner_peer_id, ""])
						_apply_player_hit_to_enemy(proj.owner_peer_id, owner_player, owner_cstate, enemy, proj.damage, proj.knockback, proj.stagger_duration, 1.0, 0.0, proj.is_heavy, "arcane_zap", proj.knockback_hitstun_sec)
					proj.alive = false
					break

		if proj.alive:
			alive_list.append(proj)

	projectiles = alive_list


func _trigger_projectile_splash(
	proj: ProjectileBody,
	players_by_peer: Dictionary,
	combat_states_by_peer: Dictionary
) -> void:
	var splash_sfx: String = "pyroclasm_boom" if proj.skill_id == "wizard_pyroclasm" else "heavy_stagger"
	_queue_rich_event("aoe_ring", proj.position, proj.tint_color, [proj.splash_radius, 0.28, proj.owner_peer_id, splash_sfx])
	var owner_player: PlayerController = players_by_peer.get(proj.owner_peer_id, null) as PlayerController
	var owner_cstate: PlayerCombatState = combat_states_by_peer.get(proj.owner_peer_id, null) as PlayerCombatState
	if owner_player == null or owner_cstate == null:
		return
	for enemy: EnemyController in enemies:
		if not is_instance_valid(enemy) or not enemy.is_alive():
			continue
		if proj.position.distance_to(enemy.get_world_aabb().get_center()) <= proj.splash_radius + 14.0:
			_apply_player_hit_to_enemy(proj.owner_peer_id, owner_player, owner_cstate, enemy, proj.damage, proj.knockback, proj.stagger_duration, 1.0, 0.0, true, splash_sfx, proj.knockback_hitstun_sec)


func _step_bump_damage(
	players_by_peer: Dictionary,
	combat_states_by_peer: Dictionary,
	defeated_peers: Array[int]
) -> void:
	for enemy: EnemyController in enemies:
		if not is_instance_valid(enemy) or not enemy.is_alive() or enemy.is_evading():
			continue
		# Fairness: staggered enemies never deal contact bump damage.
		if enemy.ai_state == EnemyController.AIState.STAGGERED:
			continue
		if enemy.ai_state == EnemyController.AIState.ATTACK and enemy.config.attack_type == MobConfig.MobAttackType.TELEGRAPHED_CHARGE:
			continue
		var enemy_rect: Rect2 = enemy.get_world_aabb()
		for peer_val: Variant in players_by_peer.keys():
			var peer_id: int = int(peer_val)
			var player: PlayerController = players_by_peer[peer_id] as PlayerController
			var cstate: PlayerCombatState = combat_states_by_peer.get(peer_id, null) as PlayerCombatState
			if not is_instance_valid(player) or player.is_ghost or cstate == null:
				continue
			if cstate.has_bump_immunity():
				continue
			if not cstate.can_take_bump_from(enemy.mob_uid):
				continue
			if enemy_rect.intersects(_get_player_aabb(player)):
				cstate.mark_bump_grace(enemy.mob_uid, enemy.config.bump_grace_sec)
				_apply_enemy_hit_to_player(
					peer_id,
					player,
					cstate,
					enemy.config.bump_damage,
					enemy.global_position,
					enemy.config.bump_knockback,
					defeated_peers,
					enemy,
					false,
					true
				)


func _apply_player_hit_to_enemy(
	peer_id: int,
	player: PlayerController,
	combat_state: PlayerCombatState,
	enemy: EnemyController,
	damage: float,
	knockback: Vector2,
	stagger: float,
	slow_mult: float,
	slow_sec: float,
	is_heavy: bool = false,
	hit_sfx: String = "sword_hit",
	hitstun_sec: float = 0.22
) -> bool:
	combat_state.enter_combat()
	var res: Dictionary = enemy.apply_hit(damage, knockback, stagger, slow_mult, slow_sec, peer_id, player.global_position, hitstun_sec)
	var outcome: String = str(res.get("outcome", ""))
	var text_pos: Vector2 = enemy.global_position + Vector2(0.0, -enemy.config.collider_size.y - 12.0)

	if outcome == "evade":
		_queue_text("EVADE", text_pos, Color(0.85, 0.85, 0.92, 1.0), TEXT_STYLE_INFO)
		return false
	elif outcome == "hit":
		var did_stagger: bool = bool(res.get("staggered", false))
		var heavy_impact: bool = is_heavy or did_stagger
		var dir_x: float = 1.0 if enemy.global_position.x >= player.global_position.x else -1.0
		var impact_pos: Vector2 = enemy.get_world_aabb().get_center()
		var impact_color: Color = Color(1.0, 0.72, 0.24, 1.0) if heavy_impact else Color(1.0, 0.94, 0.65, 1.0)
		var final_sfx: String = "heavy_stagger" if (did_stagger and hit_sfx == "sword_hit") else hit_sfx
		_queue_rich_event("hit_impact", impact_pos, impact_color, [dir_x, 1 if heavy_impact else 0, 1, enemy.mob_uid, peer_id, final_sfx])

		var num_color: Color = Color(1.0, 0.82, 0.26, 1.0) if heavy_impact else Color(1.0, 0.94, 0.62, 1.0)
		_queue_text("-%d" % int(roundf(float(res["damage"]))), text_pos, num_color, TEXT_STYLE_HEAVY if heavy_impact else TEXT_STYLE_BASIC)
		if did_stagger:
			_queue_text("STAGGER!", text_pos + Vector2(0.0, -16.0), Color(1.0, 0.62, 0.22, 1.0), TEXT_STYLE_HEAVY)
		if slow_sec > 0.0 and slow_mult < 1.0:
			_queue_text("SLOWED", text_pos + Vector2(0.0, -14.0), Color(0.55, 0.92, 1.0, 1.0), TEXT_STYLE_INFO)
		if bool(res.get("killed", false)):
			var is_boss_kill: bool = enemy.config != null and enemy.config.is_boss
			if is_boss_kill:
				_on_boss_killed()
			pending_kills.append({
				"mob_config": enemy.config,
				"death_pos": enemy.global_position,
				"damage_by_peer": enemy.damage_by_peer.duplicate(),
				"is_boss": is_boss_kill,
			})
		return true
	return false


func _apply_enemy_hit_to_player(
	peer_id: int,
	player: PlayerController,
	combat_state: PlayerCombatState,
	raw_damage: float,
	source_pos: Vector2,
	raw_knockback: Vector2,
	defeated_peers: Array[int],
	attacker_enemy: EnemyController = null,
	is_heavy_attack: bool = false,
	is_bump: bool = false
) -> void:
	var res: Dictionary = combat_state.apply_incoming_damage(raw_damage, source_pos, player, raw_knockback)
	var outcome: String = str(res.get("outcome", ""))
	var text_pos: Vector2 = player.global_position + Vector2(0.0, -56.0)
	var hit_center: Vector2 = player.global_position + Vector2(0.0, -24.0)
	var dir_x: float = 1.0 if player.global_position.x >= source_pos.x else -1.0

	if outcome == "dodge":
		_queue_text("DODGE!", text_pos, Color(0.45, 0.95, 0.88, 1.0), TEXT_STYLE_BLOCK)
	elif outcome == "absorb":
		_queue_text("ABSORBED!", text_pos, Color(0.45, 0.94, 1.0, 1.0), TEXT_STYLE_BLOCK)
		_queue_rich_event("shield_block_hit", hit_center, Color(0.45, 0.94, 1.0, 1.0), [-dir_x, 0, peer_id, "barrier_chime"])
	elif outcome == "block":
		var dmg: int = int(roundf(float(res["damage"])))
		var label: String = "BLOCKED!" if dmg <= 0 else "BLOCKED (-%d)" % dmg
		_queue_text(label, text_pos, Color(0.42, 0.92, 1.0, 1.0), TEXT_STYLE_BLOCK)
		_queue_rich_event("shield_block_hit", hit_center + Vector2(-dir_x * 14.0, 0.0), Color(0.38, 0.92, 1.0, 1.0), [-dir_x, 1 if is_heavy_attack else 0, peer_id, "shield_clang"])
		# Knight Heavy Block: recoil & stagger the charging enemy (clamped safely inside arena bounds for Boss).
		if is_heavy_attack and is_instance_valid(attacker_enemy):
			var bounds: Vector2 = floor_node.get_horizontal_bounds()
			var min_x: float = (floor_node.arena_barrier_x + 42.0) if (is_dungeon and attacker_enemy.config != null and attacker_enemy.config.is_boss) else bounds.x
			var max_x: float = bounds.y - 32.0
			attacker_enemy.apply_block_recoil(player.global_position, min_x, max_x)
			_queue_rich_event("hit_impact", attacker_enemy.get_world_aabb().get_center(), Color(0.42, 0.94, 1.0, 1.0), [-dir_x, 1, 1, attacker_enemy.mob_uid, peer_id, ""])
	elif outcome == "hit":
		var abs_amt: int = int(roundf(float(res.get("absorbed", 0.0))))
		var dmg_amt: int = int(roundf(float(res["damage"])))
		var hit_lbl: String = "-%d (%d abs)" % [dmg_amt, abs_amt] if abs_amt > 0 else "-%d" % dmg_amt
		if is_bump:
			_queue_text(hit_lbl, text_pos, Color(0.72, 0.74, 0.78, 0.85), TEXT_STYLE_BUMP)
		else:
			var col: Color = Color(1.0, 0.30, 0.32, 1.0) if is_heavy_attack else Color(1.0, 0.42, 0.40, 1.0)
			_queue_text(hit_lbl, text_pos, col, TEXT_STYLE_HEAVY if is_heavy_attack else TEXT_STYLE_BASIC)
			_queue_rich_event("hit_impact", hit_center, col, [dir_x, 1 if is_heavy_attack else 0, 2, peer_id, peer_id, "heavy_stagger" if is_heavy_attack else "sword_hit"])

	if bool(res.get("died", false)) and not defeated_peers.has(peer_id):
		defeated_peers.append(peer_id)


func export_enemy_packets() -> Array:
	var packets: Array = []
	for enemy: EnemyController in enemies:
		if is_instance_valid(enemy) and enemy.is_alive():
			packets.append(enemy.export_snapshot().to_packet())
	return packets


func export_projectile_packets() -> Array:
	var packets: Array = []
	for proj: ProjectileBody in projectiles:
		if proj.alive:
			packets.append(proj.to_snapshot().to_packet())
	return packets


func consume_pending_events() -> Array:
	var out: Array = pending_events.duplicate()
	pending_events.clear()
	return out


func consume_pending_kills() -> Array[Dictionary]:
	var out: Array[Dictionary] = pending_kills.duplicate()
	pending_kills.clear()
	return out


func consume_pending_notices() -> Array[Dictionary]:
	var out: Array[Dictionary] = pending_notices.duplicate()
	pending_notices.clear()
	return out


func queue_floating_text(text: String, world_pos: Vector2, color: Color, style: int = TEXT_STYLE_INFO) -> void:
	_queue_text(text, world_pos, color, style)


func queue_dodge_feedback(peer_id: int, player: PlayerController) -> void:
	if not is_instance_valid(player):
		return
	var pos: Vector2 = player.global_position
	_queue_rich_event("afterimage", pos, Color(0.96, 0.56, 0.62, 0.85), [float(player.facing), 0.22, 1])
	_queue_rich_event("sfx", pos + Vector2(0.0, -16.0), Color.WHITE, [float(peer_id), 0.0, "dodge_whoosh"])


func _queue_text(text: String, world_pos: Vector2, color: Color, style: int = TEXT_STYLE_BASIC) -> void:
	pending_events.append(["text", world_pos.x, world_pos.y, color.to_rgba32(), text, float(style)])


func _queue_event(kind: String, world_pos: Vector2, color: Color, param_a: float, param_b: float) -> void:
	pending_events.append([kind, world_pos.x, world_pos.y, color.to_rgba32(), param_a, param_b])


func _queue_rich_event(kind: String, world_pos: Vector2, color: Color, extras: Array) -> void:
	var ev: Array = [kind, world_pos.x, world_pos.y, color.to_rgba32()]
	ev.append_array(extras)
	pending_events.append(ev)


static func _get_player_aabb(player: PlayerController) -> Rect2:
	var h: float = 28.0 if player.current_state == PlayerController.MoveState.CROUCH or player.current_state == PlayerController.MoveState.DODGE_ROLL else 48.0
	return Rect2(player.global_position + Vector2(-12.0, -h), Vector2(24.0, h))

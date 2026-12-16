class_name DevBotPilot
extends RefCounted
## Client-only development Auto-Pilot (Slice 0.5).
## Generates standard PlayerInputFrame packets sent over real ENet so 2-3 player
## dungeon teamplay can be solo-tested without any special server AI hooks.
## Pauses cleanly in Ghost state, ignores EVADE_RESET mobs, and never blocks manual E prompts.

const ENGAGE_RANGE_PX: float = 520.0
const FOLLOW_STOP_DIST_PX: float = 85.0
const WIZARD_IDEAL_MIN_PX: float = 135.0
const WIZARD_IDEAL_MAX_PX: float = 225.0
const JUMP_COOLDOWN_SEC: float = 0.50
const JUMP_HOLD_SEC: float = 0.22

var _jump_cd: float = 0.0
var _jump_hold_timer: float = 0.0
var _stall_timer: float = 0.0
var _last_x: float = 0.0
var _has_last_x: bool = false


func reset() -> void:
	_jump_cd = 0.0
	_jump_hold_timer = 0.0
	_stall_timer = 0.0
	_has_last_x = false


func generate_frame(
	seq: int,
	delta: float,
	local_player: PlayerController,
	local_snap: PlayerSnapshot,
	enemies: Array[EnemyProxy],
	remotes: Array[RemotePlayerProxy]
) -> PlayerInputFrame:
	var frame: PlayerInputFrame = PlayerInputFrame.new()
	frame.seq = seq
	frame.aim_dir = Vector2(float(local_player.facing), 0.0)

	# Pause cleanly while dead / Ghost or before first authoritative snapshot arrives.
	if local_player.is_ghost or local_snap == null or local_snap.is_ghost:
		reset()
		return frame

	_jump_cd = maxf(0.0, _jump_cd - delta)
	if _jump_hold_timer > 0.0:
		_jump_hold_timer = maxf(0.0, _jump_hold_timer - delta)
		frame.jump_held = true

	var my_pos: Vector2 = local_player.global_position
	var my_center: Vector2 = my_pos + Vector2(0.0, -24.0)

	var nearest_enemy: EnemyProxy = _find_nearest_active_enemy(my_pos, enemies)
	var party_info: Dictionary = _inspect_party(my_pos, local_snap, remotes)
	var nearest_ally: RemotePlayerProxy = party_info["nearest_ally"] as RemotePlayerProxy
	var lowest_hp_ratio: float = float(party_info["lowest_hp_ratio"])
	var any_party_in_combat: bool = bool(party_info["any_in_combat"])

	var class_id: String = local_snap.class_id
	var move_target_pos: Vector2 = my_pos
	var has_move_target: bool = false

	if class_id == "monk":
		var ally_or_enemy_combat: bool = any_party_in_combat or local_snap.in_combat
		if lowest_hp_ratio < 0.75 and _can_use_skill(local_snap, 2, 24.0):
			frame.skill_slot_pressed = 2 # Mending Pulse
		elif ally_or_enemy_combat and _can_use_skill(local_snap, 1, 18.0):
			frame.skill_slot_pressed = 1 # Spirit Barrier
		elif nearest_enemy != null:
			var enemy_pos: Vector2 = nearest_enemy.get_world_position()
			var dist_e: float = my_pos.distance_to(enemy_pos)
			if dist_e <= 68.0 and _can_use_skill(local_snap, 0, 0.0):
				frame.skill_slot_pressed = 0 # Palm Strike
				frame.aim_dir = _dir_to(my_center, enemy_pos + Vector2(0.0, -20.0), local_player.facing)

		if nearest_ally != null:
			var ally_pos: Vector2 = nearest_ally.global_position
			if nearest_enemy != null and my_pos.distance_to(ally_pos) < 160.0 and lowest_hp_ratio >= 0.75:
				move_target_pos = nearest_enemy.get_world_position()
				has_move_target = my_pos.distance_to(move_target_pos) > 46.0
			elif my_pos.distance_to(ally_pos) > FOLLOW_STOP_DIST_PX:
				move_target_pos = ally_pos
				has_move_target = true
		elif nearest_enemy != null:
			move_target_pos = nearest_enemy.get_world_position()
			has_move_target = my_pos.distance_to(move_target_pos) > 46.0

	elif class_id == "wizard":
		if nearest_enemy != null:
			var enemy_pos: Vector2 = nearest_enemy.get_world_position()
			var enemy_center: Vector2 = enemy_pos + Vector2(0.0, -24.0)
			frame.aim_dir = _dir_to(my_center, enemy_center, local_player.facing)

			var dx: float = enemy_pos.x - my_pos.x
			var abs_dx: float = absf(dx)
			if abs_dx < WIZARD_IDEAL_MIN_PX:
				frame.move_axis = -signf(dx) if abs_dx > 4.0 else -float(local_player.facing)
			elif abs_dx > WIZARD_IDEAL_MAX_PX:
				move_target_pos = enemy_pos
				has_move_target = true

			if abs_dx <= 420.0:
				if _can_use_skill(local_snap, 2, 26.0):
					frame.skill_slot_pressed = 2 # Pyroclasm
				elif _can_use_skill(local_snap, 0, 8.0):
					frame.skill_slot_pressed = 0 # Arcane Bolt
		elif nearest_ally != null and my_pos.distance_to(nearest_ally.global_position) > FOLLOW_STOP_DIST_PX + 20.0:
			move_target_pos = nearest_ally.global_position
			has_move_target = true

	elif class_id == "bandit":
		if nearest_enemy != null:
			var enemy_pos: Vector2 = nearest_enemy.get_world_position()
			var dist_e: float = my_pos.distance_to(enemy_pos)
			frame.aim_dir = _dir_to(my_center, enemy_pos + Vector2(0.0, -24.0), local_player.facing)
			if dist_e > 48.0:
				move_target_pos = enemy_pos
				has_move_target = true

			var my_hp_ratio: float = local_snap.hp / maxf(1.0, local_snap.max_hp)
			if not local_snap.is_stealthed and (my_hp_ratio < 0.6 or dist_e > 140.0) and _can_use_skill(local_snap, 1, 0.0):
				frame.skill_slot_pressed = 1 # Vanish
			elif dist_e <= 125.0 and (nearest_enemy.has_bleed() or dist_e > 66.0) and _can_use_skill(local_snap, 3, 0.0):
				frame.skill_slot_pressed = 3 # Shadow Lunge
			elif dist_e <= 62.0 and not nearest_enemy.has_bleed() and _can_use_skill(local_snap, 2, 0.0):
				frame.skill_slot_pressed = 2 # Serrated Cut
			elif dist_e <= 60.0 and _can_use_skill(local_snap, 0, 0.0):
				frame.skill_slot_pressed = 0 # Twin Daggers
		elif nearest_ally != null and my_pos.distance_to(nearest_ally.global_position) > FOLLOW_STOP_DIST_PX:
			move_target_pos = nearest_ally.global_position
			has_move_target = true

	elif class_id == "trapper":
		if nearest_enemy != null:
			var enemy_pos: Vector2 = nearest_enemy.get_world_position()
			var enemy_center: Vector2 = enemy_pos + Vector2(0.0, -24.0)
			frame.aim_dir = _dir_to(my_center, enemy_center, local_player.facing)
			var dx: float = enemy_pos.x - my_pos.x
			var abs_dx: float = absf(dx)

			if abs_dx < 75.0 and _can_use_skill(local_snap, 1, 0.0):
				frame.skill_slot_pressed = 1 # Disengage Vault
			elif local_player.is_on_floor() and abs_dx <= 210.0 and _can_use_skill(local_snap, 2, 0.0):
				frame.skill_slot_pressed = 2 # Bear Trap
			elif local_player.is_on_floor() and abs_dx <= 220.0 and _can_use_skill(local_snap, 3, 0.0):
				frame.skill_slot_pressed = 3 # Caltrops
			elif abs_dx <= 450.0 and _can_use_skill(local_snap, 0, 0.0):
				frame.skill_slot_pressed = 0 # Hunting Shot

			if abs_dx < WIZARD_IDEAL_MIN_PX:
				frame.move_axis = -signf(dx) if abs_dx > 4.0 else -float(local_player.facing)
			elif abs_dx > WIZARD_IDEAL_MAX_PX:
				move_target_pos = enemy_pos
				has_move_target = true
		elif nearest_ally != null and my_pos.distance_to(nearest_ally.global_position) > FOLLOW_STOP_DIST_PX + 20.0:
			move_target_pos = nearest_ally.global_position
			has_move_target = true

	elif class_id == "mystic":
		var ally_or_self_combat: bool = any_party_in_combat or local_snap.in_combat
		if (lowest_hp_ratio < 0.85 or ally_or_self_combat) and _can_use_skill(local_snap, 1, 16.0):
			frame.skill_slot_pressed = 1 # Rejuvenation HoT
		elif nearest_enemy != null:
			var enemy_pos: Vector2 = nearest_enemy.get_world_position()
			var enemy_center: Vector2 = enemy_pos + Vector2(0.0, -24.0)
			frame.aim_dir = _dir_to(my_center, enemy_center, local_player.facing)
			var dx: float = enemy_pos.x - my_pos.x
			var abs_dx: float = absf(dx)

			if abs_dx <= 440.0:
				if not nearest_enemy.has_status("curse_frailty") and _can_use_skill(local_snap, 2, 18.0):
					frame.skill_slot_pressed = 2 # Curse of Frailty
				elif _can_use_skill(local_snap, 3, 22.0):
					frame.skill_slot_pressed = 3 # Soul Siphon
				elif _can_use_skill(local_snap, 0, 6.0):
					frame.skill_slot_pressed = 0 # Spirit Bolt

			if abs_dx < WIZARD_IDEAL_MIN_PX:
				frame.move_axis = -signf(dx) if abs_dx > 4.0 else -float(local_player.facing)
			elif abs_dx > WIZARD_IDEAL_MAX_PX:
				move_target_pos = enemy_pos
				has_move_target = true
		elif nearest_ally != null and my_pos.distance_to(nearest_ally.global_position) > FOLLOW_STOP_DIST_PX + 20.0:
			move_target_pos = nearest_ally.global_position
			has_move_target = true

	else:
		# Knight (default melee vanguard — uses 3 Challenging Shout when an ally pulls aggro!)
		if nearest_enemy != null:
			var enemy_pos: Vector2 = nearest_enemy.get_world_position()
			var dist_e: float = my_pos.distance_to(enemy_pos)
			frame.aim_dir = _dir_to(my_center, enemy_pos + Vector2(0.0, -24.0), local_player.facing)
			if dist_e > 50.0:
				move_target_pos = enemy_pos
				has_move_target = true

			var ally_has_aggro: bool = (
				nearest_enemy.target_peer_id > 0
				and nearest_enemy.target_peer_id != local_snap.peer_id
				and nearest_enemy.taunt_remaining <= 0.1
			)
			var enemy_winding_up: bool = nearest_enemy.ai_state == EnemyController.AIState.WINDUP
			if ally_has_aggro and dist_e <= 250.0 and _can_use_skill(local_snap, 4, 0.0):
				frame.skill_slot_pressed = 4 # Challenging Shout (Taunt)
			elif enemy_winding_up and dist_e <= 240.0 and _can_use_skill(local_snap, 1, 0.0):
				frame.skill_slot_pressed = 1 # Shield Block
			elif dist_e <= 58.0 and _can_use_skill(local_snap, 2, 0.0):
				frame.skill_slot_pressed = 2 # Shield Bash
			elif dist_e <= 66.0 and _can_use_skill(local_snap, 0, 0.0):
				frame.skill_slot_pressed = 0 # Broadsword Slash
		elif nearest_ally != null and my_pos.distance_to(nearest_ally.global_position) > FOLLOW_STOP_DIST_PX:
			move_target_pos = nearest_ally.global_position
			has_move_target = true

	if has_move_target and is_zero_approx(frame.move_axis):
		var target_dx: float = move_target_pos.x - my_pos.x
		if absf(target_dx) > 14.0:
			frame.move_axis = signf(target_dx)

	# Simple obstacle & vertical platform jumping while moving.
	if absf(frame.move_axis) > 0.1:
		if _has_last_x and absf(my_pos.x - _last_x) < 1.5:
			_stall_timer += delta
		else:
			_stall_timer = 0.0
	else:
		_stall_timer = 0.0
	_last_x = my_pos.x
	_has_last_x = true

	var target_above: bool = has_move_target and (move_target_pos.y < my_pos.y - 44.0) and absf(move_target_pos.x - my_pos.x) < 150.0
	var blocked_obstacle: bool = absf(frame.move_axis) > 0.1 and (local_player.is_on_wall() or _stall_timer >= 0.28)
	if local_player.is_on_floor() and _jump_cd <= 0.0 and (blocked_obstacle or target_above):
		frame.jump_just_pressed = true
		frame.jump_held = true
		_jump_cd = JUMP_COOLDOWN_SEC
		_jump_hold_timer = JUMP_HOLD_SEC
		_stall_timer = 0.0

	return frame


func _find_nearest_active_enemy(my_pos: Vector2, enemies: Array[EnemyProxy]) -> EnemyProxy:
	var best: EnemyProxy = null
	var best_dist: float = ENGAGE_RANGE_PX
	for e: EnemyProxy in enemies:
		if not is_instance_valid(e):
			continue
		# Ignore mobs that are evading/resetting or dead.
		if e.ai_state == EnemyController.AIState.EVADE_RESET or e.ai_state == EnemyController.AIState.DEAD:
			continue
		var d: float = my_pos.distance_to(e.get_world_position())
		if d < best_dist:
			best_dist = d
			best = e
	return best


func _inspect_party(
	my_pos: Vector2,
	local_snap: PlayerSnapshot,
	remotes: Array[RemotePlayerProxy]
) -> Dictionary:
	var nearest_ally: RemotePlayerProxy = null
	var nearest_dist: float = INF
	var lowest_hp_ratio: float = clampf(local_snap.hp / maxf(1.0, local_snap.max_hp), 0.0, 1.0)
	var any_in_combat: bool = local_snap.in_combat

	for r: RemotePlayerProxy in remotes:
		if not is_instance_valid(r):
			continue
		if not r.is_party_member() or r.is_ghost_peer():
			continue
		if r.hp_ratio < lowest_hp_ratio:
			lowest_hp_ratio = r.hp_ratio
		if r.in_combat:
			any_in_combat = true
		var d: float = my_pos.distance_to(r.global_position)
		if d < nearest_dist:
			nearest_dist = d
			nearest_ally = r

	return {
		"nearest_ally": nearest_ally,
		"lowest_hp_ratio": lowest_hp_ratio,
		"any_in_combat": any_in_combat,
	}


func _can_use_skill(snap: PlayerSnapshot, slot_index: int, mana_cost: float) -> bool:
	if slot_index < 0 or slot_index >= snap.skill_cooldowns.size():
		return false
	if float(snap.skill_cooldowns[slot_index]) > 0.05:
		return false
	if mana_cost > 0.0 and snap.mana < mana_cost:
		return false
	return true


func _dir_to(from_pos: Vector2, to_pos: Vector2, fallback_facing: int) -> Vector2:
	var diff: Vector2 = to_pos - from_pos
	if diff.length_squared() > 1.0:
		return diff.normalized()
	return Vector2(float(fallback_facing), 0.0)

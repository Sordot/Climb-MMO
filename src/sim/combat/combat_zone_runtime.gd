class_name CombatZoneRuntime
extends RefCounted
## Authoritative server-side combat simulation scoped to ONE isolated (floor_id, layer_id) SubViewport.
## Manages wing-only enemy spawns, player skill execution, projectiles, bump damage,
## Arcane Blink terrain/bounds clamping, and scoped combat VFX/floating-text events.

const ENEMY_BODY_SCENE: PackedScene = preload("res://scenes/entities/enemies/enemy_body.tscn")
const BOSS_BODY_SCENE: PackedScene = preload("res://scenes/entities/enemies/boss_body.tscn")
const LAYER_WORLD_SOLID_MASK: int = 1
const LAYER_ONE_WAY_PLATFORM_MASK: int = 2
const LAYER_TRAP_SURFACE_MASK: int = 3 # world_solid (1) | one_way_platform (2)
const BOMB_GRAVITY: float = 980.0
const BOMB_DEFAULT_RANGE_PX: float = 260.0
const GROUND_PLACE_DEFAULT_RANGE_PX: float = 180.0
const GROUND_PLACE_SNAP_MAX_DROP_PX: float = 160.0
const TRAP_SNAP_MAX_DIST_PX: float = 160.0
const CORPSE_GROUND_SNAP_MAX_DIST_PX: float = 360.0
const SKINNABLE_CORPSE_LIFETIME_SEC: float = 28.0
const SKINNABLE_CORPSE_INTERACT_RADIUS: float = 52.0
const SKINNABLE_CORPSE_MAX_DY: float = 44.0
const MAX_TRAPS_PER_OWNER: int = 3

class SkinnableCorpse extends RefCounted:
	var corpse_uid: int = 0
	var mob_cfg: MobConfig = null
	var position: Vector2 = Vector2.ZERO
	var remaining_sec: float = SKINNABLE_CORPSE_LIFETIME_SEC
	## peer_id -> true (all credited/tagged peers eligible to skin this corpse personally)
	var eligible_peers: Dictionary = {}
	## peer_id -> true (peers who already skinned their personal yield)
	var skinned_by: Dictionary = {}


class ActiveGadget extends RefCounted:
	var gadget_uid: int = 0
	## "flare" (15s +5% non-stacking damage aura, 160 px) or "decoy" (5s / 90 HP non-boss taunt, 200 px)
	var kind: String = ""
	var owner_peer_id: int = 0
	var position: Vector2 = Vector2.ZERO
	var remaining_sec: float = 15.0
	var max_duration_sec: float = 15.0
	var hp: float = 90.0
	var max_hp: float = 90.0
	var radius: float = 160.0

const BLAST_BOMB_DAMAGE: float = 55.0
const BLAST_BOMB_RADIUS_PX: float = 84.0
const BLAST_BOMB_STAGGER_SEC: float = 0.45
const PRISM_FLARE_DURATION_SEC: float = 15.0
const PRISM_FLARE_RADIUS_PX: float = 160.0
const CLOCKWORK_DECOY_DURATION_SEC: float = 5.0
const CLOCKWORK_DECOY_HP: float = 90.0
const CLOCKWORK_DECOY_TAUNT_RADIUS_PX: float = 200.0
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
var traps: Array[TrapBody] = []
var skinnable_corpses: Array[SkinnableCorpse] = []
var skinnable_corpses_dirty: bool = false
var active_gadgets: Array[ActiveGadget] = []
var active_gadgets_dirty: bool = false
var pending_events: Array = []
var pending_kills: Array[Dictionary] = []
var pending_notices: Array[Dictionary] = []
var pending_fishing_interrupts: Array[int] = []
var pending_craft_interrupts: Array[int] = []

var _next_mob_uid: int = 1
var _next_proj_uid: int = 1
var _next_trap_uid: int = 1
var _next_corpse_uid: int = 1
var _next_gadget_uid: int = 1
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
		if not is_dungeon and floor_node.has_central_hub:
			var hb: Vector2 = floor_node.get_hub_bounds()
			enemy.hub_exclusion_enabled = true
			enemy.hub_min_x = hb.x
			enemy.hub_max_x = hb.y
		container.add_child(enemy)
		enemy.configure(uid, marker.mob_config, marker.global_position)
		enemies.append(enemy)
		if is_boss_mob and enemy is BossController:
			boss_controller = enemy as BossController


## Guardrail: Raycasts downward onto world_solid | one_way_platform (up to 160 px) so Bear Trap / Caltrops
## always anchor cleanly to a surface. Returns Vector2 or null if no surface is below.
func find_trap_ground_pos(feet_pos: Vector2) -> Variant:
	if not is_instance_valid(floor_node):
		return null
	var space_state: PhysicsDirectSpaceState2D = floor_node.get_world_2d().direct_space_state
	var ray_from: Vector2 = feet_pos + Vector2(0.0, -8.0)
	var ray_to: Vector2 = feet_pos + Vector2(0.0, TRAP_SNAP_MAX_DIST_PX)
	var ray: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(ray_from, ray_to, LAYER_TRAP_SURFACE_MASK)
	var hit: Dictionary = space_state.intersect_ray(ray)
	if hit.is_empty():
		return null
	var hit_pos: Vector2 = hit["position"] as Vector2
	var bounds: Vector2 = floor_node.get_horizontal_bounds()
	var min_x: float = bounds.x + 12.0
	if is_dungeon and arena_sealed and feet_pos.x >= floor_node.arena_barrier_x:
		min_x = maxf(min_x, floor_node.arena_barrier_x + 20.0)
	hit_pos.x = clampf(hit_pos.x, min_x, bounds.y - 12.0)
	return hit_pos


## Raycasts downward onto world_solid | one_way_platform so flying mob corpses (e.g. Cavern Bat)
## land cleanly on walkable terrain below their death position.
func snap_corpse_to_ground(death_pos: Vector2) -> Vector2:
	var snapped: Vector2 = death_pos
	if is_instance_valid(floor_node) and floor_node.is_inside_tree() and floor_node.get_world_2d() != null:
		var space_state: PhysicsDirectSpaceState2D = floor_node.get_world_2d().direct_space_state
		var ray_from: Vector2 = death_pos + Vector2(0.0, -10.0)
		var ray_to: Vector2 = death_pos + Vector2(0.0, CORPSE_GROUND_SNAP_MAX_DIST_PX)
		var ray: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(ray_from, ray_to, LAYER_TRAP_SURFACE_MASK)
		var hit: Dictionary = space_state.intersect_ray(ray)
		if not hit.is_empty():
			snapped = hit["position"] as Vector2
		else:
			snapped.y = minf(death_pos.y, 0.0)
		var bounds: Vector2 = floor_node.get_horizontal_bounds()
		var min_x: float = bounds.x + 16.0
		if is_dungeon and arena_sealed and death_pos.x >= floor_node.arena_barrier_x:
			min_x = maxf(min_x, floor_node.arena_barrier_x + 24.0)
		snapped.x = clampf(snapped.x, min_x, bounds.y - 16.0)
	return snapped


func spawn_skinnable_corpse(mob_cfg: MobConfig, death_pos: Vector2, eligible_peer_ids: Array[int]) -> SkinnableCorpse:
	if mob_cfg == null or not mob_cfg.is_skinnable or mob_cfg.skin_yield_item_id.is_empty() or eligible_peer_ids.is_empty():
		return null
	var corpse: SkinnableCorpse = SkinnableCorpse.new()
	corpse.corpse_uid = _next_corpse_uid
	_next_corpse_uid += 1
	corpse.mob_cfg = mob_cfg
	corpse.position = snap_corpse_to_ground(death_pos)
	corpse.remaining_sec = SKINNABLE_CORPSE_LIFETIME_SEC
	for pid: int in eligible_peer_ids:
		corpse.eligible_peers[pid] = true
	skinnable_corpses.append(corpse)
	skinnable_corpses_dirty = true
	return corpse


func find_skinnable_corpse_for_peer(peer_id: int, feet_pos: Vector2) -> SkinnableCorpse:
	var best: SkinnableCorpse = null
	var best_d: float = INF
	for corpse: SkinnableCorpse in skinnable_corpses:
		if corpse == null or corpse.remaining_sec <= 0.0:
			continue
		if not corpse.eligible_peers.has(peer_id) or corpse.skinned_by.has(peer_id):
			continue
		if absf(feet_pos.x - corpse.position.x) <= SKINNABLE_CORPSE_INTERACT_RADIUS and absf(feet_pos.y - corpse.position.y) <= SKINNABLE_CORPSE_MAX_DY:
			var d: float = feet_pos.distance_to(corpse.position)
			if d < best_d:
				best_d = d
				best = corpse
	return best


func get_skinnable_corpse_by_uid(corpse_uid: int) -> SkinnableCorpse:
	for corpse: SkinnableCorpse in skinnable_corpses:
		if corpse != null and corpse.corpse_uid == corpse_uid:
			return corpse
	return null


func mark_corpse_skinned(corpse_uid: int, peer_id: int) -> bool:
	var corpse: SkinnableCorpse = get_skinnable_corpse_by_uid(corpse_uid)
	if corpse == null or not corpse.eligible_peers.has(peer_id) or corpse.skinned_by.has(peer_id):
		return false
	corpse.skinned_by[peer_id] = true
	skinnable_corpses_dirty = true
	return true


func export_skinnable_corpses_for_peer(peer_id: int) -> Array:
	var out: Array = []
	for corpse: SkinnableCorpse in skinnable_corpses:
		if corpse == null or corpse.mob_cfg == null or corpse.remaining_sec <= 0.0:
			continue
		if not corpse.eligible_peers.has(peer_id) or corpse.skinned_by.has(peer_id):
			continue
		out.append([
			corpse.corpse_uid,
			corpse.mob_cfg.mob_id,
			corpse.mob_cfg.display_name,
			corpse.mob_cfg.skin_req_level,
			corpse.position.x,
			corpse.position.y,
			corpse.remaining_sec,
			corpse.mob_cfg.skin_required_tool_tier,
		])
	return out


func _step_skinnable_corpses(delta: float) -> void:
	if skinnable_corpses.is_empty():
		return
	var kept: Array[SkinnableCorpse] = []
	var changed: bool = false
	for corpse: SkinnableCorpse in skinnable_corpses:
		if corpse == null:
			changed = true
			continue
		corpse.remaining_sec -= delta
		var all_skinned: bool = corpse.skinned_by.size() >= corpse.eligible_peers.size()
		if corpse.remaining_sec <= 0.0 or all_skinned:
			changed = true
			continue
		kept.append(corpse)
	if changed:
		skinnable_corpses = kept
		skinnable_corpses_dirty = true


func remove_traps_for_peer(peer_id: int) -> void:
	if traps.is_empty():
		return
	var kept: Array[TrapBody] = []
	for t: TrapBody in traps:
		if t.owner_peer_id != peer_id:
			kept.append(t)
	traps = kept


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
	var damage_mult: float = float(resolved.get("damage_mult", 1.0))
	var stagger: float = float(resolved["stagger"])
	var knockback: Vector2 = resolved["knockback"] as Vector2
	var mana_refund: float = float(resolved["mana_refund"])
	var shield_amt: float = float(resolved["shield"])
	var heal_amt: float = float(resolved["heal"])
	var heal_mult: float = float(resolved.get("heal_mult", 1.0))
	var dir_x: int = 1 if aim_dir.x >= 0.0 else -1
	if absf(aim_dir.x) < 0.05:
		dir_x = player.facing

	# Guardrail: Read +50% Ambush bonus BEFORE clearing Stealth on offensive opening skills.
	var ambush_bonus: float = 0.0
	var is_basic_slot: bool = (skill.slot_index == 0)
	var is_offensive: bool = (
		is_basic_slot
		or skill.delivery_type == SkillConfig.DeliveryType.MELEE_ARC
		or skill.delivery_type == SkillConfig.DeliveryType.DASH_MELEE
		or skill.delivery_type == SkillConfig.DeliveryType.PROJECTILE
		or skill.delivery_type == SkillConfig.DeliveryType.GROUND_AOE
		or skill.delivery_type == SkillConfig.DeliveryType.SOUL_SIPHON
	)
	if is_offensive:
		ambush_bonus = combat_state.status_effects.consume_stealth_opener_bonus()

	# Slot 0 (LMB Basic Attack) dispatches dynamically from the equipped weapon's profile:
	# Bow & Wand fire authoritative 0-mana projectiles; melee weapons use weapon reach, speed, and weight.
	if is_basic_slot:
		var is_ranged_basic: bool = bool(resolved.get("is_ranged", false))
		if is_ranged_basic:
			var shot_dir: Vector2 = aim_dir.normalized() if aim_dir.length_squared() > 0.0001 else Vector2(float(player.facing), 0.0)
			var w_type_r: int = int(resolved.get("weapon_type", int(ItemConfig.WeaponType.WAND_1H)))
			var cls_id_r: String = combat_state.class_config.class_id if combat_state.class_config != null else ""
			var v_kind_r: int = resolve_player_projectile_visual_kind(cls_id_r, skill.skill_id, w_type_r)
			var proj_dmg_r: float = roundf(damage * (1.0 + ambush_bonus))
			var proj_spd_r: float = float(resolved.get("proj_speed", 540.0))
			var proj_rng_r: float = float(resolved.get("range_px", 440.0))
			var proj_rad_r: float = float(resolved.get("proj_radius", 7.0))
			var proj_tint_r: Color = resolved.get("proj_tint", skill.tint_color) as Color
			var shot_sfx_r: String = str(resolved.get("weapon_sfx", "arcane_zap"))
			# Give Mystic Wand basics distinct luminous gold/emerald spirit identity & resonant bell cast SFX.
			if v_kind_r == ProjectileBody.VisualKind.MYSTIC_SPIRIT_BOLT:
				proj_tint_r = Color(0.54, 0.96, 0.72, 1.0).lerp(proj_tint_r, 0.22)
				shot_sfx_r = "spirit_cast"
			_spawn_player_projectile(
				peer_id,
				player,
				combat_state,
				shot_dir,
				skill,
				proj_dmg_r,
				damage_mult,
				Vector2.ZERO,
				0.0,
				combat_state.get_threat_multiplier() * skill.threat_multiplier,
				0.0,
				0.0,
				v_kind_r,
				shot_sfx_r,
				players_by_peer,
				combat_states_by_peer,
				party_service,
				proj_spd_r,
				proj_rng_r,
				proj_rad_r,
				proj_tint_r,
				0.0
			)
		else:
			var combo_step: int = combat_state.consume_next_melee_combo_step()
			var w_type: int = int(resolved.get("weapon_type", int(ItemConfig.WeaponType.NUNCHUCKS)))
			var is_dw_b: bool = bool(resolved.get("is_dual_wield", false))
			var w_reach: float = float(resolved.get("range_px", skill.hitbox_size.x))
			var w_height: float = float(resolved.get("hitbox_h", skill.hitbox_size.y))
			if w_type == int(ItemConfig.WeaponType.STAFF_2H) and combo_step == 1:
				# 2H Staff Step 2: Extended long-reach forward polearm thrust!
				w_reach += 4.0
				w_height = 30.0
			elif w_type == int(ItemConfig.WeaponType.DAGGER) and combo_step == 1:
				# Dagger Step 2: Slightly taller upward/cross swipe.
				w_height = maxf(w_height, 28.0)
			var w_heavy: bool = bool(resolved.get("is_heavy", skill.is_heavy_hit))
			var w_sfx: String = str(resolved.get("weapon_sfx", ""))
			var w_hitstun: float = float(resolved.get("knockback_hitstun", skill.knockback_hitstun_sec))
			var valid_hits_b: int = _execute_melee_box(
				peer_id,
				player,
				combat_state,
				skill,
				dir_x,
				damage,
				damage_mult,
				knockback,
				stagger,
				ambush_bonus,
				w_reach,
				w_heavy,
				w_sfx,
				w_hitstun,
				w_height,
				w_type,
				combo_step,
				is_dw_b
			)
			if valid_hits_b > 0:
				if mana_refund > 0.0:
					var refunded_b: float = combat_state.refund_mana(mana_refund)
					if refunded_b > 0.0:
						_queue_text("+%d MP" % int(roundf(refunded_b)), player.global_position + Vector2(0.0, -58.0), Color(0.45, 0.78, 1.0, 1.0), TEXT_STYLE_INFO)
				if skill.grants_chi_empowerment:
					combat_state.grant_chi_empowerment()
		return

	match skill.delivery_type:
		SkillConfig.DeliveryType.SELF_BUFF_BLOCK:
			combat_state.activate_shield_block(skill, dir_x)
			_queue_rich_event("block_start", player.global_position + Vector2(float(dir_x) * 16.0, -24.0), skill.tint_color, [float(dir_x), skill.active_duration, peer_id, "shield_clang"])

		SkillConfig.DeliveryType.MELEE_ARC:
			var valid_hits: int = _execute_melee_box(peer_id, player, combat_state, skill, dir_x, damage, damage_mult, knockback, stagger, ambush_bonus)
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
			_execute_melee_box(peer_id, player, combat_state, skill, dir_x, damage, damage_mult, knockback, stagger, ambush_bonus)

		SkillConfig.DeliveryType.PROJECTILE:
			var proj_dir: Vector2 = aim_dir.normalized() if aim_dir.length_squared() > 0.0001 else Vector2(float(player.facing), 0.0)
			var proj_dmg: float = roundf(damage * (1.0 + ambush_bonus))
			var cls_id_p: String = combat_state.class_config.class_id if combat_state.class_config != null else ""
			var v_kind_p: int = resolve_player_projectile_visual_kind(cls_id_p, skill.skill_id, int(ItemConfig.WeaponType.NONE))
			var cast_sfx: String = skill.sfx_override if not skill.sfx_override.is_empty() else ("pyro_cast" if skill.skill_id == "wizard_pyroclasm" else "arcane_zap")
			_spawn_player_projectile(
				peer_id,
				player,
				combat_state,
				proj_dir,
				skill,
				proj_dmg,
				damage_mult,
				knockback,
				stagger,
				combat_state.get_threat_multiplier() * skill.threat_multiplier,
				0.0,
				0.0,
				v_kind_p,
				cast_sfx,
				players_by_peer,
				combat_states_by_peer,
				party_service
			)

		SkillConfig.DeliveryType.SOUL_SIPHON:
			var siphon_dir: Vector2 = aim_dir.normalized() if aim_dir.length_squared() > 0.0001 else Vector2(float(player.facing), 0.0)
			var siphon_dmg: float = roundf(damage * (1.0 + ambush_bonus))
			var siphon_sfx: String = "spirit_cast"
			_spawn_player_projectile(
				peer_id,
				player,
				combat_state,
				siphon_dir,
				skill,
				siphon_dmg,
				damage_mult,
				knockback,
				stagger,
				combat_state.get_threat_multiplier() * skill.threat_multiplier,
				heal_amt,
				skill.ally_range,
				ProjectileBody.VisualKind.SOUL_SIPHON,
				siphon_sfx,
				players_by_peer,
				combat_states_by_peer,
				party_service
			)

		SkillConfig.DeliveryType.TELEPORT_BLINK:
			_execute_arcane_blink(peer_id, player, aim_dir, skill)

		SkillConfig.DeliveryType.GROUND_AOE:
			_execute_ground_aoe(peer_id, player, combat_state, skill, roundf(damage * (1.0 + ambush_bonus)), damage_mult, knockback, stagger)

		SkillConfig.DeliveryType.SHIELD_ALLY:
			_execute_spirit_barrier(peer_id, player, combat_state, skill, shield_amt, players_by_peer, combat_states_by_peer, party_service)

		SkillConfig.DeliveryType.HEAL_PULSE:
			_execute_mending_pulse(peer_id, player, combat_state, skill, heal_amt, players_by_peer, combat_states_by_peer, party_service)

		SkillConfig.DeliveryType.TAUNT_AOE:
			_execute_challenging_shout(peer_id, player, combat_state, skill)

		SkillConfig.DeliveryType.SELF_STATUS:
			_execute_self_status(peer_id, player, combat_state, skill)

		SkillConfig.DeliveryType.DISENGAGE_VAULT:
			_execute_disengage_vault(peer_id, player, aim_dir, skill)

		SkillConfig.DeliveryType.PLACE_TRAP:
			_execute_place_trap(peer_id, player, skill, damage, damage_mult)

		SkillConfig.DeliveryType.HOT_ALLY:
			_execute_hot_ally(peer_id, player, combat_state, skill, heal_mult, players_by_peer, combat_states_by_peer, party_service)


## Computes deterministic upward-biased melee hitbox Rect2 anchored cleanly above ground level (y <= -4).
## Guardrail: Taller Mace/Axe (44 px) and Greatsword (54 px) hitboxes expand strictly UPWARD to catch
## swooping Bats and leaping Vipers without dipping below y = 0.
static func compute_melee_hit_rect(
	feet_pos: Vector2,
	dir_x: int,
	box_w: float,
	box_h: float,
	explicit_offset_x: float = -1.0
) -> Rect2:
	var sign_x: float = 1.0 if dir_x >= 0 else -1.0
	var offset_x: float = explicit_offset_x if explicit_offset_x > 0.0 else (box_w * 0.5 + 4.0)
	var bottom_y: float = -4.0 if box_h > 34.0 else -8.0
	var center_y: float = bottom_y - box_h * 0.5
	var center: Vector2 = feet_pos + Vector2(sign_x * offset_x, center_y)
	var expanded_size: Vector2 = Vector2(box_w + MELEE_BACK_OVERLAP_PX, box_h)
	var shifted_center: Vector2 = center - Vector2(sign_x * (MELEE_BACK_OVERLAP_PX * 0.5), 0.0)
	return Rect2(shifted_center - expanded_size * 0.5, expanded_size)


func _execute_melee_box(
	peer_id: int,
	player: PlayerController,
	combat_state: PlayerCombatState,
	skill: SkillConfig,
	dir_x: int,
	damage: float,
	damage_mult: float,
	knockback: Vector2,
	stagger: float,
	ambush_bonus: float = 0.0,
	reach_override: float = -1.0,
	heavy_override: bool = false,
	sfx_override_str: String = "",
	hitstun_override: float = -1.0,
	height_override: float = -1.0,
	weapon_type_int: int = 0,
	combo_step: int = 0,
	is_dual_wield: bool = false
) -> int:
	# Forgiving melee origin: overlap back-edge by 10 px across player body center so hugging mobs never slip behind.
	var box_w: float = reach_override if reach_override > 1.0 else skill.hitbox_size.x
	var box_h: float = height_override if height_override > 1.0 else maxf(24.0, skill.hitbox_size.y)
	var explicit_ox: float = -1.0 if reach_override > 1.0 else skill.hitbox_offset.x
	var hit_rect: Rect2 = compute_melee_hit_rect(player.global_position, dir_x, box_w, box_h, explicit_ox)
	var center: Vector2 = hit_rect.get_center()

	var is_heavy_swing: bool = skill.is_heavy_hit or heavy_override
	var swing_sfx: String = sfx_override_str if not sfx_override_str.is_empty() else (skill.sfx_override if not skill.sfx_override.is_empty() else ("monk_palm" if skill.skill_id.begins_with("monk_") else "sword_swing"))
	var base_hit_sfx: String = "heavy_stagger" if is_heavy_swing else ("monk_palm" if (swing_sfx == "monk_palm" or swing_sfx == "nunchuck_swing") else "sword_hit")
	var eff_hitstun: float = hitstun_override if hitstun_override >= 0.0 else skill.knockback_hitstun_sec
	_queue_rich_event("melee_arc", center, skill.tint_color, [
		box_w,
		box_h,
		dir_x,
		1 if (is_heavy_swing or ambush_bonus > 0.0) else 0,
		peer_id,
		swing_sfx,
		weapon_type_int,
		combo_step,
		1 if is_dual_wield else 0,
	])

	var threat_mult: float = combat_state.get_threat_multiplier() * skill.threat_multiplier
	var valid_hits: int = 0
	for enemy: EnemyController in enemies:
		if not is_instance_valid(enemy) or not enemy.is_alive():
			continue
		if hit_rect.intersects(enemy.get_world_aabb()):
			# Compute additive positional / status bonuses (Backstab + Ambush + Bleeding target).
			var bonus_pct: float = ambush_bonus
			var is_backstab: bool = false
			if skill.backstab_bonus_pct > 0.0:
				var rel_x: float = player.global_position.x - enemy.global_position.x
				if (rel_x * float(enemy.facing)) < -2.0:
					bonus_pct += skill.backstab_bonus_pct
					is_backstab = true
			var is_bleed_bonus: bool = false
			if skill.bleed_bonus_pct > 0.0 and enemy.status_effects.has_bleed():
				bonus_pct += skill.bleed_bonus_pct
				is_bleed_bonus = true

			var final_dmg: float = roundf(damage * (1.0 + bonus_pct))
			var heavy_hit: bool = is_heavy_swing or is_backstab or ambush_bonus > 0.0 or is_bleed_bonus
			var hit_sfx: String = "heavy_stagger" if heavy_hit else base_hit_sfx
			if _apply_player_hit_to_enemy(
				peer_id,
				player,
				combat_state,
				enemy,
				final_dmg,
				knockback,
				stagger,
				skill.slow_multiplier,
				skill.slow_duration,
				heavy_hit,
				hit_sfx,
				eff_hitstun,
				threat_mult,
				skill.applies_status_ids,
				damage_mult,
				weapon_type_int
			):
				valid_hits += 1
				var tag_pos: Vector2 = enemy.global_position + Vector2(0.0, -enemy.config.collider_size.y - 28.0)
				if ambush_bonus > 0.0 and is_backstab:
					_queue_text("AMBUSH BACKSTAB!", tag_pos, Color(0.92, 0.56, 1.0, 1.0), TEXT_STYLE_HEAVY)
				elif ambush_bonus > 0.0:
					_queue_text("AMBUSH!", tag_pos, Color(0.84, 0.52, 1.0, 1.0), TEXT_STYLE_HEAVY)
				elif is_backstab:
					_queue_text("BACKSTAB!", tag_pos, Color(1.0, 0.82, 0.34, 1.0), TEXT_STYLE_HEAVY)
				elif is_bleed_bonus:
					_queue_text("RUPTURE!", tag_pos, Color(1.0, 0.42, 0.46, 1.0), TEXT_STYLE_HEAVY)
	return valid_hits


func _execute_challenging_shout(
	peer_id: int,
	player: PlayerController,
	combat_state: PlayerCombatState,
	skill: SkillConfig
) -> void:
	var center: Vector2 = player.global_position + Vector2(0.0, -24.0)
	_queue_rich_event("aoe_ring", center, skill.tint_color, [skill.aoe_radius, 0.38, peer_id, "taunt_shout", "shout_wave"])
	var taunted_any: bool = false
	for enemy: EnemyController in enemies:
		if not is_instance_valid(enemy) or not enemy.is_alive() or enemy.is_evading():
			continue
		if center.distance_to(enemy.get_world_aabb().get_center()) <= skill.aoe_radius + 20.0:
			if enemy.apply_taunt(peer_id, skill.taunt_duration):
				taunted_any = true
				var tpos: Vector2 = enemy.global_position + Vector2(0.0, -enemy.config.collider_size.y - 18.0)
				_queue_text("TAUNTED!", tpos, Color(1.0, 0.82, 0.24, 1.0), TEXT_STYLE_HEAVY)
	if taunted_any:
		combat_state.enter_combat()


func _execute_self_status(
	peer_id: int,
	player: PlayerController,
	combat_state: PlayerCombatState,
	skill: SkillConfig
) -> void:
	var applied_stealth: bool = false
	for eid: String in skill.applies_status_ids:
		var cfg: StatusEffectConfig = StatusEffectRegistry.get_effect(eid)
		if cfg != null:
			combat_state.status_effects.apply_effect(cfg, peer_id, false, 1.0)
			if cfg.is_stealth:
				applied_stealth = true
	if applied_stealth:
		# Guardrail: Vanish immediately clears this Bandit's threat from all enemies in the instance.
		for enemy: EnemyController in enemies:
			if is_instance_valid(enemy):
				enemy.clear_peer_threat(peer_id)
		_queue_rich_event("blink_flash", player.global_position + Vector2(0.0, -24.0), skill.tint_color, [26.0, 0.28, peer_id, "stealth_vanish", "vanish_smoke"])
		_queue_text("VANISH", player.global_position + Vector2(0.0, -58.0), Color(0.72, 0.62, 1.0, 1.0), TEXT_STYLE_INFO)


func _execute_disengage_vault(
	peer_id: int,
	player: PlayerController,
	aim_dir: Vector2,
	skill: SkillConfig
) -> void:
	# Guardrail: Launch opposite cursor's horizontal direction (fallback opposite facing),
	# clamped cleanly against world_solid, floor bounds, and Sunken Den's active ArenaBarrier.
	var aim_x: int = 1 if aim_dir.x >= 0.0 else -1
	if absf(aim_dir.x) < 0.05:
		aim_x = player.facing
	var vault_dir: int = -aim_x
	var start_pos: Vector2 = player.global_position
	var bounds: Vector2 = floor_node.get_horizontal_bounds()
	var min_x: float = bounds.x + 12.0
	if is_dungeon and arena_sealed and start_pos.x >= floor_node.arena_barrier_x:
		min_x = maxf(min_x, floor_node.arena_barrier_x + 24.0)
	var max_x: float = bounds.y - 12.0

	var avail_dist: float = (start_pos.x - min_x) if vault_dir < 0 else (max_x - start_pos.x)
	var space_state: PhysicsDirectSpaceState2D = floor_node.get_world_2d().direct_space_state
	var probe_from: Vector2 = start_pos + Vector2(0.0, -24.0)
	var probe_to: Vector2 = probe_from + Vector2(float(vault_dir) * 110.0, 0.0)
	var ray: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(probe_from, probe_to, LAYER_WORLD_SOLID_MASK)
	ray.exclude = [player.get_rid()]
	var hit: Dictionary = space_state.intersect_ray(ray)
	if not hit.is_empty():
		var hit_dist: float = absf((hit["position"] as Vector2).x - probe_from.x) - 14.0
		avail_dist = minf(avail_dist, maxf(0.0, hit_dist))

	var horiz_scale: float = clampf(avail_dist / 96.0, 0.0, 1.0)
	for step_i: int in range(3):
		var gpos: Vector2 = start_pos + Vector2(float(vault_dir) * float(step_i) * 12.0 * horiz_scale, -float(step_i) * 8.0)
		_queue_rich_event("afterimage", gpos, skill.tint_color, [float(aim_x), 0.22 - float(step_i) * 0.03, 0])

	var impulse: Vector2 = Vector2(float(vault_dir) * skill.dash_impulse.x * horiz_scale, skill.dash_impulse.y)
	player.apply_combat_impulse(impulse, true)
	_queue_rich_event("sfx", start_pos + Vector2(0.0, -20.0), skill.tint_color, [float(peer_id), 0.0, skill.sfx_override if not skill.sfx_override.is_empty() else "dodge_whoosh"])


func _execute_place_trap(
	peer_id: int,
	player: PlayerController,
	skill: SkillConfig,
	burst_damage: float,
	power_mult: float
) -> void:
	var ground_pos_val: Variant = find_trap_ground_pos(player.global_position)
	if ground_pos_val == null:
		return
	var ground_pos: Vector2 = ground_pos_val as Vector2

	# Enforce FIFO max 3 active traps per Trapper inside this zone instance.
	var owner_traps: Array[TrapBody] = []
	for t: TrapBody in traps:
		if t.alive and t.owner_peer_id == peer_id:
			owner_traps.append(t)
	while owner_traps.size() >= MAX_TRAPS_PER_OWNER:
		var oldest: TrapBody = owner_traps.pop_front() as TrapBody
		oldest.alive = false
		traps.erase(oldest)

	var trap: TrapBody = TrapBody.new()
	trap.trap_uid = _next_trap_uid
	_next_trap_uid += 1
	trap.owner_peer_id = peer_id
	trap.trap_kind = skill.trap_kind if not skill.trap_kind.is_empty() else "bear_trap"
	trap.position = ground_pos
	trap.radius = skill.trap_radius
	trap.arm_remaining = skill.trap_arm_sec
	trap.lifetime_remaining = skill.trap_lifetime_sec
	trap.burst_damage = burst_damage
	trap.tick_interval_sec = skill.trap_tick_interval_sec
	trap.tick_damage = roundf(skill.trap_tick_damage * power_mult) if skill.trap_tick_damage > 0.0 else 0.0
	trap.applies_status_ids = skill.applies_status_ids.duplicate()
	trap.tint_color = skill.tint_color
	trap.power_mult = power_mult
	trap.is_heavy = skill.is_heavy_hit
	traps.append(trap)

	_queue_rich_event("aoe_ring", ground_pos + Vector2(0.0, -4.0), skill.tint_color, [maxf(18.0, skill.trap_radius * 0.65), 0.20, peer_id, "trap_place", "trap_glint"])


func _execute_hot_ally(
	caster_peer_id: int,
	caster_player: PlayerController,
	caster_cstate: PlayerCombatState,
	skill: SkillConfig,
	heal_mult: float,
	players_by_peer: Dictionary,
	combat_states_by_peer: Dictionary,
	party_service: PartyService
) -> void:
	var target_peer_id: int = caster_peer_id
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
			target_peer_id = member_id
			target_player = ally
			target_cstate = ally_cs

	for eid: String in skill.applies_status_ids:
		var cfg: StatusEffectConfig = StatusEffectRegistry.get_effect(eid)
		if cfg != null:
			target_cstate.status_effects.apply_effect(cfg, caster_peer_id, false, heal_mult)

	if target_cstate.is_in_combat():
		caster_cstate.enter_combat()
	_add_healing_threat(caster_peer_id, target_peer_id, 12.0 * heal_mult)

	var caster_center: Vector2 = caster_player.global_position + Vector2(0.0, -24.0)
	var target_center: Vector2 = target_player.global_position + Vector2(0.0, -24.0)
	if target_player != caster_player:
		_queue_rich_event("tether", caster_center, skill.tint_color, [target_center.x, target_center.y, caster_peer_id, ""])
	_queue_rich_event("aoe_ring", target_center, skill.tint_color, [32.0, 0.28, caster_peer_id, "heal_chime", "rejuv_burst"])
	_queue_text("REJUVENATION", target_player.global_position + Vector2(0.0, -64.0), Color(0.36, 0.98, 0.56, 1.0), TEXT_STYLE_HEAL)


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
	var target_peer_id: int = caster_peer_id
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
			target_peer_id = member_id
			target_player = ally
			target_cstate = ally_cs

	var applied_shield: float = target_cstate.apply_shield(final_shield, skill.shield_duration)
	if target_cstate.is_in_combat():
		caster_cstate.enter_combat()
	_add_healing_threat(caster_peer_id, target_peer_id, applied_shield)

	var tag: String = "+%d SHIELD!" % int(applied_shield) if empower_mult > 1.0 else "+%d SHIELD" % int(applied_shield)
	var caster_center: Vector2 = caster_player.global_position + Vector2(0.0, -24.0)
	var target_center: Vector2 = target_player.global_position + Vector2(0.0, -24.0)
	if target_player != caster_player:
		_queue_rich_event("tether", caster_center, Color(0.45, 0.94, 1.0, 1.0), [target_center.x, target_center.y, caster_peer_id, ""])
	_queue_rich_event("aoe_ring", target_center, skill.tint_color, [36.0, 0.30, caster_peer_id, "barrier_chime", "chi_barrier"])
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
	_queue_rich_event("aoe_ring", center, skill.tint_color, [skill.ally_range * 0.55, 0.32, caster_peer_id, "heal_chime", "chi_mend"])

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
		if healed > 0.0:
			_add_healing_threat(caster_peer_id, target_id, healed)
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
	damage_mult: float,
	knockback: Vector2,
	stagger: float
) -> void:
	var center: Vector2 = player.global_position + Vector2(0.0, -24.0)
	_queue_rich_event("aoe_ring", center, skill.tint_color, [skill.aoe_radius, 0.34, peer_id, "frost_crackle", "frost_nova"])
	var threat_mult: float = combat_state.get_threat_multiplier() * skill.threat_multiplier

	for enemy: EnemyController in enemies:
		if not is_instance_valid(enemy) or not enemy.is_alive():
			continue
		var enemy_center: Vector2 = enemy.get_world_aabb().get_center()
		if center.distance_to(enemy_center) <= skill.aoe_radius + 16.0:
			_apply_player_hit_to_enemy(peer_id, player, combat_state, enemy, damage, knockback, stagger, skill.slow_multiplier, skill.slow_duration, skill.is_heavy_hit, "frost_crackle", skill.knockback_hitstun_sec, threat_mult, skill.applies_status_ids, damage_mult)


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


## Resolves deterministic ProjectileBody.VisualKind from class, skill, and equipped weapon (zero RGB heuristics).
static func resolve_player_projectile_visual_kind(class_id: String, skill_id: String, weapon_type: int) -> int:
	if skill_id == "wizard_pyroclasm":
		return ProjectileBody.VisualKind.PYROCLASM_FIREBALL
	if skill_id == "mystic_curse_frailty":
		return ProjectileBody.VisualKind.CURSE_HEX
	if skill_id == "mystic_soul_siphon":
		return ProjectileBody.VisualKind.SOUL_SIPHON
	if weapon_type == int(ItemConfig.WeaponType.BOW_2H) or skill_id == "trapper_hunting_shot":
		return ProjectileBody.VisualKind.ARROW
	if class_id == "mystic" or skill_id == "mystic_spirit_bolt":
		return ProjectileBody.VisualKind.MYSTIC_SPIRIT_BOLT
	return ProjectileBody.VisualKind.WIZARD_ARCANE_BOLT


## Computes exact pixel-aligned, left/right mirror-symmetric projectile muzzle origin anchored at the
## weapon's hand/tip height (incorporating per-race integer weapon_offset cleanly).
static func compute_projectile_muzzle_origin(
	feet_pos: Vector2,
	facing_dir: int,
	aim_dir: Vector2,
	visual_kind: int,
	race_weapon_offset: Vector2i = Vector2i.ZERO
) -> Vector2:
	var dir_x: float = 1.0 if facing_dir >= 0 else -1.0
	var norm_aim: Vector2 = aim_dir.normalized() if aim_dir.length_squared() > 0.0001 else Vector2(dir_x, 0.0)
	var base_x: float = 16.0
	var base_y: float = -24.0
	match visual_kind:
		ProjectileBody.VisualKind.ARROW:
			base_x = 16.0
			base_y = -22.0
		ProjectileBody.VisualKind.WIZARD_ARCANE_BOLT, ProjectileBody.VisualKind.MYSTIC_SPIRIT_BOLT:
			base_x = 18.0
			base_y = -23.0
		_:
			base_x = 16.0
			base_y = -24.0
	var local_x: float = (base_x + float(race_weapon_offset.x)) * dir_x
	var local_y: float = base_y + float(race_weapon_offset.y)
	return feet_pos + Vector2(local_x, local_y) + norm_aim * 4.0


static func resolve_projectile_impact_sfx(visual_kind: int, is_wall_hit: bool) -> String:
	match visual_kind:
		ProjectileBody.VisualKind.ARROW:
			return "arrow_hit"
		ProjectileBody.VisualKind.PYROCLASM_FIREBALL:
			return "pyroclasm_boom"
		ProjectileBody.VisualKind.CURSE_HEX:
			return "arcane_impact" if is_wall_hit else "curse_cast"
		ProjectileBody.VisualKind.SOUL_SIPHON:
			return "arcane_impact" if is_wall_hit else "spirit_cast"
		_:
			return "arcane_impact"


func _spawn_player_projectile(
	peer_id: int,
	player: PlayerController,
	combat_state: PlayerCombatState,
	dir: Vector2,
	skill: SkillConfig,
	damage: float,
	power_mult: float,
	knockback: Vector2,
	stagger: float,
	threat_mult: float,
	siphon_heal: float,
	siphon_range: float,
	visual_kind: int,
	launch_sfx: String,
	players_by_peer: Dictionary = {},
	combat_states_by_peer: Dictionary = {},
	party_service: PartyService = null,
	speed_override: float = -1.0,
	range_override: float = -1.0,
	radius_override: float = -1.0,
	tint_override: Color = Color(0.0, 0.0, 0.0, 0.0),
	hitstun_override: float = -1.0
) -> void:
	var norm_dir: Vector2 = dir.normalized() if dir.length_squared() > 0.0001 else Vector2(float(player.facing), 0.0)
	var face_dir: int = (1 if norm_dir.x >= 0.0 else -1) if absf(norm_dir.x) > 0.05 else player.facing
	var race_cfg: RaceConfig = RaceRegistry.get_race(combat_state.race_id) if combat_state != null else null
	var race_wep_off: Vector2i = race_cfg.get_slot_offset("weapon") if race_cfg != null else Vector2i.ZERO
	var shoulder_pos: Vector2 = player.global_position + Vector2(0.0, -23.0 + float(race_wep_off.y))
	var muzzle_pos: Vector2 = compute_projectile_muzzle_origin(player.global_position, face_dir, norm_dir, visual_kind, race_wep_off)
	var final_tint: Color = tint_override if tint_override.a > 0.01 else skill.tint_color
	var is_heavy_launch: bool = skill.is_heavy_hit or visual_kind == ProjectileBody.VisualKind.PYROCLASM_FIREBALL

	# Emit synchronized ranged launch event (drives recoil, facing-locked release anim, muzzle flare, and launch SFX).
	_queue_rich_event("proj_launch", muzzle_pos, final_tint, [
		visual_kind,
		norm_dir.x,
		norm_dir.y,
		peer_id,
		launch_sfx,
		1 if is_heavy_launch else 0,
	])

	var proj: ProjectileBody = ProjectileBody.new()
	proj.proj_uid = _next_proj_uid
	_next_proj_uid += 1
	proj.owner_peer_id = peer_id
	proj.is_enemy = false
	proj.is_ground_wave = false
	proj.visual_kind = visual_kind
	proj.spawn_origin = shoulder_pos
	proj.first_tick = true
	proj.position = muzzle_pos
	var p_speed: float = speed_override if speed_override > 1.0 else skill.projectile_speed
	var p_range: float = range_override if range_override > 1.0 else skill.projectile_range
	var p_radius: float = radius_override if radius_override > 0.5 else skill.projectile_radius
	proj.velocity = norm_dir * p_speed
	proj.radius = p_radius
	proj.hitbox_half_size = Vector2(p_radius, p_radius)
	proj.max_travel = p_range
	proj.damage = damage
	proj.knockback = knockback
	proj.knockback_hitstun_sec = hitstun_override if hitstun_override >= 0.0 else skill.knockback_hitstun_sec
	proj.stagger_duration = stagger
	proj.splash_radius = skill.splash_radius
	proj.is_heavy = is_heavy_launch
	proj.skill_id = skill.skill_id
	proj.threat_multiplier = threat_mult
	proj.applies_status_ids = skill.applies_status_ids.duplicate()
	proj.status_power_mult = power_mult
	proj.siphon_heal_amount = siphon_heal
	proj.siphon_ally_range = siphon_range
	proj.tint_color = final_tint

	# Guardrail: Shoulder-to-muzzle ray prevents spawning inside or tunneling through thin 32px solid walls.
	if is_instance_valid(floor_node):
		var space_state: PhysicsDirectSpaceState2D = floor_node.get_world_2d().direct_space_state
		var muzzle_ray: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(shoulder_pos, muzzle_pos, LAYER_WORLD_SOLID_MASK)
		muzzle_ray.hit_from_inside = true
		var wall_hit: Dictionary = space_state.intersect_ray(muzzle_ray)
		if not wall_hit.is_empty():
			var hit_pt: Vector2 = wall_hit["position"] as Vector2
			# Check if a point-blank enemy stands in the short shoulder..wall gap first!
			var pb_rect: Rect2 = _build_swept_proj_rect(shoulder_pos, hit_pt, proj.hitbox_half_size)
			for enemy: EnemyController in enemies:
				if not is_instance_valid(enemy) or not enemy.is_alive():
					continue
				if pb_rect.intersects(enemy.get_world_aabb()):
					proj.position = hit_pt
					_resolve_player_projectile_enemy_hit(proj, enemy, player, combat_state, players_by_peer, combat_states_by_peer, party_service)
					return
			proj.position = hit_pt
			if proj.splash_radius > 0.0:
				_trigger_projectile_splash(proj, players_by_peer, combat_states_by_peer)
			else:
				_queue_projectile_impact(proj, true)
			return

	projectiles.append(proj)


func _spawn_enemy_ground_wave(
	enemy: EnemyController,
	origin: Vector2,
	facing_dir: int,
	pre_hit_peers: Dictionary = {},
	custom_tint: Color = Color(0.98, 0.62, 0.16, 1.0)
) -> void:
	# Guard: never spawn a ground shockwave inside or on the far side of a solid wall/pillar.
	if is_instance_valid(floor_node):
		var space_state: PhysicsDirectSpaceState2D = floor_node.get_world_2d().direct_space_state
		var check_from: Vector2 = enemy.global_position + Vector2(0.0, -10.0)
		var check_to: Vector2 = origin + Vector2(float(facing_dir) * 8.0, 0.0)
		var spawn_ray: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(check_from, check_to, LAYER_WORLD_SOLID_MASK)
		spawn_ray.hit_from_inside = true
		if not space_state.intersect_ray(spawn_ray).is_empty():
			return

	var proj: ProjectileBody = ProjectileBody.new()
	proj.proj_uid = _next_proj_uid
	_next_proj_uid += 1
	proj.owner_mob_uid = enemy.mob_uid
	proj.is_enemy = true
	proj.is_ground_wave = true
	proj.visual_kind = ProjectileBody.VisualKind.GROUND_WAVE
	proj.position = origin
	var spd: float = enemy.config.shockwave_speed if enemy.config.is_boss else enemy.config.attack_speed
	var dmg: float = enemy.config.shockwave_damage if enemy.config.is_boss else enemy.config.attack_damage
	proj.velocity = Vector2(float(facing_dir) * spd, 0.0)
	proj.radius = 7.0
	proj.hitbox_half_size = Vector2(16.0, 7.0)
	proj.max_travel = enemy.config.attack_range_travel
	proj.damage = dmg
	proj.knockback = enemy.config.attack_knockback
	proj.tint_color = custom_tint
	for pid_val: Variant in pre_hit_peers.keys():
		proj.hit_targets[int(pid_val)] = true
	projectiles.append(proj)


func _execute_spore_cloud_burst(
	enemy: EnemyController,
	origin: Vector2,
	radius: float,
	hit_peers: Dictionary,
	players_by_peer: Dictionary,
	combat_states_by_peer: Dictionary,
	defeated_peers: Array[int],
	status_id: String = ""
) -> void:
	_queue_rich_event("aoe_ring", origin, Color(0.32, 0.96, 0.78, 1.0), [radius, 0.34, 0, "beetle_hiss"])
	var rad_sq: float = radius * radius
	for peer_val: Variant in players_by_peer.keys():
		var peer_id: int = int(peer_val)
		if hit_peers.has(peer_id):
			continue
		var player: PlayerController = players_by_peer[peer_id] as PlayerController
		var cstate: PlayerCombatState = combat_states_by_peer.get(peer_id, null) as PlayerCombatState
		if not is_instance_valid(player) or player.is_ghost or cstate == null:
			continue
		var p_rect: Rect2 = _get_player_aabb(player)
		var closest: Vector2 = Vector2(
			clampf(origin.x, p_rect.position.x, p_rect.end.x),
			clampf(origin.y, p_rect.position.y, p_rect.end.y)
		)
		if origin.distance_squared_to(closest) <= rad_sq:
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
				false,
				status_id
			)


func _execute_dual_ground_pound(
	enemy: EnemyController,
	origin: Vector2,
	hit_peers: Dictionary,
	players_by_peer: Dictionary,
	combat_states_by_peer: Dictionary,
	defeated_peers: Array[int]
) -> void:
	_queue_rich_event("aoe_ring", origin + Vector2(0.0, -8.0), Color(0.96, 0.56, 0.22, 1.0), [56.0, 0.28, 0, "golem_slam"])
	# Guardrail (Slice 0.18): Close fist-slam check runs first and records struck peers in hit_peers,
	# which is pre-populated into both spawned ground waves' hit_targets so a single slam can NEVER double-hit.
	var fist_rect: Rect2 = Rect2(origin + Vector2(-46.0, -34.0), Vector2(92.0, 34.0))
	_check_enemy_attack_rect(enemy, fist_rect, hit_peers, players_by_peer, combat_states_by_peer, defeated_peers, "")
	var wave_tint: Color = Color(0.54, 0.96, 0.56, 1.0)
	_spawn_enemy_ground_wave(enemy, origin + Vector2(-30.0, -7.0), -1, hit_peers, wave_tint)
	_spawn_enemy_ground_wave(enemy, origin + Vector2(30.0, -7.0), 1, hit_peers, wave_tint)


func dev_damage_boss_half(attacker_peer_id: int, attacker_pos: Vector2, combat_state: PlayerCombatState) -> bool:
	if not is_instance_valid(boss_controller) or not boss_controller.is_alive():
		return false
	var dmg: float = ceilf(boss_controller.max_hp * 0.5)
	if combat_state != null:
		combat_state.enter_combat()
	var res: Dictionary = boss_controller.apply_hit(dmg, Vector2.ZERO, 0.0, 1.0, 0.0, attacker_peer_id, attacker_pos)
	var text_pos: Vector2 = boss_controller.global_position + Vector2(0.0, -boss_controller.config.collider_size.y - 16.0)
	_queue_text("%d (DEV)" % int(dmg), text_pos, Color(1.0, 0.72, 0.24, 1.0))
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
func step_runtime(
	delta: float,
	players_by_peer: Dictionary,
	combat_states_by_peer: Dictionary,
	party_service: PartyService = null
) -> Array[int]:
	var defeated_peers: Array[int] = []

	# 1. Step enemies, enemy DoT/debuff status ticks, and attack actions.
	for enemy: EnemyController in enemies:
		if not is_instance_valid(enemy):
			continue
		if enemy.is_alive():
			_step_enemy_statuses(delta, enemy, combat_states_by_peer)
		var action: Dictionary = enemy.step_ai(delta, players_by_peer, _ladders, combat_states_by_peer)
		if action.is_empty():
			continue
		var action_type: String = str(action.get("type", ""))
		if action_type == "spawn_ground_shockwave":
			_spawn_enemy_ground_wave(enemy, action["origin"] as Vector2, int(action["facing"]))
		elif action_type == "spore_cloud_burst":
			_execute_spore_cloud_burst(
				enemy,
				action["origin"] as Vector2,
				float(action.get("radius", 104.0)),
				action["hit_peers"] as Dictionary,
				players_by_peer,
				combat_states_by_peer,
				defeated_peers,
				str(action.get("status_id", ""))
			)
		elif action_type == "spawn_dual_ground_shockwave":
			_execute_dual_ground_pound(
				enemy,
				action["origin"] as Vector2,
				action["hit_peers"] as Dictionary,
				players_by_peer,
				combat_states_by_peer,
				defeated_peers
			)
		elif action_type == "spawn_venom_spit":
			_spawn_enemy_venom_spit(enemy, action["origin"] as Vector2, action["target_pos"] as Vector2)
		elif action_type == "charge_hitbox":
			var rect: Rect2 = action["rect"] as Rect2
			var hit_peers: Dictionary = action["hit_peers"] as Dictionary
			var status_id: String = str(action.get("status_id", ""))
			_check_enemy_attack_rect(enemy, rect, hit_peers, players_by_peer, combat_states_by_peer, defeated_peers, status_id)
		elif action_type == "boss_phase_2":
			_handle_boss_phase_2(enemy as BossController)
		elif action_type == "cavern_tremor":
			_execute_cavern_tremor(enemy as BossController, players_by_peer, combat_states_by_peer, defeated_peers)
		elif action_type == "decoy_hit":
			_damage_decoy(int(action.get("decoy_uid", 0)), float(action.get("damage", 10.0)))

	# 2. Step player status effects (HoT heals, hostile Venom DoT ticks, stealth duration).
	_step_player_statuses(delta, players_by_peer, combat_states_by_peer, defeated_peers)

	# 3. Step server-authoritative ground traps (Bear Trap & Caltrops).
	_step_traps(delta, players_by_peer, combat_states_by_peer)

	# 4. Step projectiles & ground shockwaves.
	_step_projectiles(delta, players_by_peer, combat_states_by_peer, defeated_peers, party_service)

	# 5. Light bump contact damage with per-mob grace timers (skips staggered mobs & stealthed/immune players).
	_step_bump_damage(players_by_peer, combat_states_by_peer, defeated_peers)

	# 6. Dungeon Boss Arena Seal (2.5s grace + gentle nudge) & Full Party Wipe Reset.
	if is_dungeon and is_instance_valid(boss_controller) and boss_controller.is_alive():
		_step_boss_arena_lifecycle(delta, players_by_peer, defeated_peers)

	# 7. Step personal skinnable mob corpses (28s lifetime).
	_step_skinnable_corpses(delta)

	# 8. Step active Tinkering world gadgets (Prism Signal Flares & Clockwork Decoys).
	_step_active_gadgets(delta, players_by_peer, combat_states_by_peer)

	return defeated_peers


## Splits healing/shield threat (0.5x) across all alive enemies currently engaged with the healed/shielded ally.
func _add_healing_threat(healer_peer_id: int, ally_peer_id: int, heal_or_shield_amount: float) -> void:
	if healer_peer_id <= 0 or heal_or_shield_amount <= 0.0:
		return
	var engaged: Array[EnemyController] = []
	for enemy: EnemyController in enemies:
		if not is_instance_valid(enemy) or not enemy.is_alive() or enemy.is_evading():
			continue
		if enemy.target_peer_id == ally_peer_id or enemy.threat_by_peer.has(ally_peer_id) or enemy.target_peer_id == healer_peer_id:
			engaged.append(enemy)
	if engaged.is_empty():
		return
	var split_threat: float = (heal_or_shield_amount * 0.5) / float(engaged.size())
	for enemy: EnemyController in engaged:
		enemy.add_threat(healer_peer_id, split_threat)


func _step_enemy_statuses(delta: float, enemy: EnemyController, combat_states_by_peer: Dictionary) -> void:
	var ticks: Array[Dictionary] = enemy.status_effects.tick(delta)
	for tk: Dictionary in ticks:
		var dmg: float = float(tk.get("damage", 0.0))
		if dmg <= 0.0 or not enemy.is_alive():
			continue
		var source_peer: int = int(tk.get("source_peer_id", 0))
		var cfg: StatusEffectConfig = tk.get("config", null) as StatusEffectConfig
		# Guardrail: Null-guard source_peer_id if the caster left the wing / disconnected.
		var caster_cs: PlayerCombatState = combat_states_by_peer.get(source_peer, null) as PlayerCombatState
		var threat_mult: float = caster_cs.get_threat_multiplier() if caster_cs != null else 1.0
		if caster_cs != null:
			caster_cs.enter_combat()

		var res: Dictionary = enemy.apply_dot_tick(dmg, source_peer, threat_mult)
		if str(res.get("outcome", "")) == "hit":
			var tick_col: Color = cfg.badge_color if cfg != null else Color(0.95, 0.35, 0.45, 1.0)
			var text_pos: Vector2 = enemy.global_position + Vector2(randf_range(-10.0, 10.0), -enemy.config.collider_size.y - 10.0)
			_queue_text("%d" % int(roundf(float(res["damage"]))), text_pos, tick_col, TEXT_STYLE_BASIC)
			_queue_rich_event("dot_tick", enemy.get_world_aabb().get_center(), tick_col, [1.0, 0.0])
			if bool(res.get("killed", false)):
				_record_enemy_kill(enemy)


func _step_player_statuses(
	delta: float,
	players_by_peer: Dictionary,
	combat_states_by_peer: Dictionary,
	defeated_peers: Array[int] = []
) -> void:
	var in_safe_hub: bool = (layer_id == "hub" and not is_dungeon)
	for pid_val: Variant in combat_states_by_peer.keys():
		var target_peer: int = int(pid_val)
		var player: PlayerController = players_by_peer.get(target_peer, null) as PlayerController
		var cstate: PlayerCombatState = combat_states_by_peer.get(target_peer, null) as PlayerCombatState
		if not is_instance_valid(player) or player.is_ghost or cstate == null:
			continue
		# Guardrail: Retreating into the Central Safe Hub cleanses hostile DoTs & prevents safe-zone DoT deaths.
		if in_safe_hub:
			cstate.status_effects.clear_hostile_dots()
		var ticks: Array[Dictionary] = cstate.status_effects.tick(delta)
		cstate.refresh_kit_vitals()
		for tk: Dictionary in ticks:
			var cfg: StatusEffectConfig = tk.get("config", null) as StatusEffectConfig
			var heal_amt: float = float(tk.get("heal", 0.0))
			if heal_amt > 0.0:
				var source_peer: int = int(tk.get("source_peer_id", 0))
				var healed: float = cstate.apply_heal(heal_amt)
				if healed > 0.0:
					_queue_text("+%d" % int(roundf(healed)), player.global_position + Vector2(0.0, -56.0), Color(0.36, 0.98, 0.56, 1.0), TEXT_STYLE_HEAL)
					_queue_rich_event("dot_tick", player.global_position + Vector2(0.0, -24.0), Color(0.36, 0.98, 0.56, 1.0), [0.0, 1.0])
					_add_healing_threat(source_peer, target_peer, healed)
				if cstate.is_in_combat():
					var caster_cs: PlayerCombatState = combat_states_by_peer.get(source_peer, null) as PlayerCombatState
					if caster_cs != null:
						caster_cs.enter_combat()
			var dot_dmg: float = float(tk.get("damage", 0.0))
			if dot_dmg > 0.0 and not in_safe_hub:
				var dot_res: Dictionary = cstate.apply_dot_damage(dot_dmg, player)
				if bool(dot_res.get("fishing_interrupted", false)) and not pending_fishing_interrupts.has(target_peer):
					pending_fishing_interrupts.append(target_peer)
				if bool(dot_res.get("craft_interrupted", false)) and not pending_craft_interrupts.has(target_peer):
					pending_craft_interrupts.append(target_peer)
				var dot_out: String = str(dot_res.get("outcome", ""))
				if dot_out == "hit" or dot_out == "absorb":
					var tick_col: Color = cfg.badge_color if cfg != null else Color(0.46, 0.96, 0.34, 1.0)
					var hp_dmg: int = int(roundf(float(dot_res.get("damage", 0.0))))
					var abs_dmg: int = int(roundf(float(dot_res.get("absorbed", 0.0))))
					var lbl: String = "ABSORBED" if (dot_out == "absorb" and hp_dmg <= 0) else ("-%d (%d abs)" % [hp_dmg, abs_dmg] if abs_dmg > 0 else "-%d" % hp_dmg)
					_queue_text(lbl, player.global_position + Vector2(0.0, -56.0), tick_col, TEXT_STYLE_BASIC)
					_queue_rich_event("dot_tick", player.global_position + Vector2(0.0, -24.0), tick_col, [1.0, 0.0])
					if bool(dot_res.get("died", false)) and not defeated_peers.has(target_peer):
						defeated_peers.append(target_peer)


func _step_traps(delta: float, players_by_peer: Dictionary, combat_states_by_peer: Dictionary) -> void:
	if traps.is_empty():
		return
	var kept: Array[TrapBody] = []
	for trap: TrapBody in traps:
		if not trap.alive:
			continue
		trap.lifetime_remaining -= delta
		if trap.lifetime_remaining <= 0.0:
			trap.alive = false
			continue
		if trap.arm_remaining > 0.0:
			trap.arm_remaining = maxf(0.0, trap.arm_remaining - delta)
			kept.append(trap)
			continue

		# Decay per-mob caltrops tick cooldowns.
		var expired_cd: Array[int] = []
		for uid_val: Variant in trap.mob_tick_cooldowns.keys():
			var uid: int = int(uid_val)
			var rem: float = float(trap.mob_tick_cooldowns[uid]) - delta
			if rem <= 0.0:
				expired_cd.append(uid)
			else:
				trap.mob_tick_cooldowns[uid] = rem
		for uid: int in expired_cd:
			trap.mob_tick_cooldowns.erase(uid)

		var trap_rect: Rect2 = Rect2(trap.position + Vector2(-trap.radius, -18.0), Vector2(trap.radius * 2.0, 22.0))
		var owner_player: PlayerController = players_by_peer.get(trap.owner_peer_id, null) as PlayerController
		var owner_cs: PlayerCombatState = combat_states_by_peer.get(trap.owner_peer_id, null) as PlayerCombatState
		var threat_mult: float = owner_cs.get_threat_multiplier() if owner_cs != null else 1.0

		if trap.trap_kind == "bear_trap":
			for enemy: EnemyController in enemies:
				if not is_instance_valid(enemy) or not enemy.is_alive() or enemy.is_evading():
					continue
				if trap_rect.intersects(enemy.get_world_aabb()):
					if owner_cs != null:
						owner_cs.enter_combat()
					var res: Dictionary = enemy.apply_hit(trap.burst_damage, Vector2.ZERO, 0.0, 1.0, 0.0, trap.owner_peer_id, trap.position, 0.0, threat_mult)
					if str(res.get("outcome", "")) == "hit":
						for eid: String in trap.applies_status_ids:
							var scfg: StatusEffectConfig = StatusEffectRegistry.get_effect(eid)
							if scfg != null:
								enemy.apply_status_effect(scfg, trap.owner_peer_id, trap.power_mult)
						var epos: Vector2 = enemy.global_position + Vector2(0.0, -enemy.config.collider_size.y - 14.0)
						_queue_rich_event("hit_impact", trap.position + Vector2(0.0, -10.0), trap.tint_color, [1.0, 1, 1, enemy.mob_uid, trap.owner_peer_id, "trap_snap"])
						_queue_text("%d" % int(roundf(float(res["damage"]))), epos, Color(1.0, 0.72, 0.24, 1.0), TEXT_STYLE_HEAVY)
						_queue_text("SNARED!", epos + Vector2(0.0, -16.0), Color(0.95, 0.68, 0.22, 1.0), TEXT_STYLE_HEAVY)
						if bool(res.get("killed", false)):
							_record_enemy_kill(enemy)
					trap.alive = false
					break
		else:
			# Persistent ground hazard patch (Caltrops): slows & ticks grounded enemies walking through.
			for enemy: EnemyController in enemies:
				if not is_instance_valid(enemy) or not enemy.is_alive() or enemy.is_evading():
					continue
				if not enemy.is_on_floor():
					continue
				if trap_rect.intersects(enemy.get_world_aabb()):
					for eid: String in trap.applies_status_ids:
						var scfg: StatusEffectConfig = StatusEffectRegistry.get_effect(eid)
						if scfg != null:
							enemy.apply_status_effect(scfg, trap.owner_peer_id, trap.power_mult)
					if trap.tick_damage > 0.0 and not trap.mob_tick_cooldowns.has(enemy.mob_uid):
						trap.mob_tick_cooldowns[enemy.mob_uid] = maxf(0.25, trap.tick_interval_sec)
						if owner_cs != null:
							owner_cs.enter_combat()
						var res: Dictionary = enemy.apply_dot_tick(trap.tick_damage, trap.owner_peer_id, threat_mult)
						if str(res.get("outcome", "")) == "hit":
							var epos: Vector2 = enemy.global_position + Vector2(0.0, -enemy.config.collider_size.y - 10.0)
							_queue_text("%d" % int(roundf(float(res["damage"]))), epos, Color(0.88, 0.76, 0.42, 1.0), TEXT_STYLE_BASIC)
							if bool(res.get("killed", false)):
								_record_enemy_kill(enemy)

		if trap.alive:
			kept.append(trap)
	traps = kept


func _record_enemy_kill(enemy: EnemyController) -> void:
	var is_boss_kill: bool = enemy.config != null and enemy.config.is_boss
	if is_boss_kill:
		_on_boss_killed()
	pending_kills.append({
		"mob_config": enemy.config,
		"death_pos": enemy.global_position,
		"damage_by_peer": enemy.damage_by_peer.duplicate(),
		"is_boss": is_boss_kill,
	})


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
	defeated_peers: Array[int],
	status_id: String = ""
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
				false,
				status_id
			)


func _spawn_enemy_venom_spit(enemy: EnemyController, origin: Vector2, target_pos: Vector2) -> void:
	var proj: ProjectileBody = ProjectileBody.new()
	proj.proj_uid = _next_proj_uid
	_next_proj_uid += 1
	proj.owner_mob_uid = enemy.mob_uid
	proj.is_enemy = true
	proj.is_ground_wave = false
	proj.visual_kind = ProjectileBody.VisualKind.ENEMY_VENOM
	proj.position = origin
	var aim: Vector2 = target_pos - origin
	if aim.length_squared() < 4.0:
		aim = Vector2(float(enemy.facing), -0.6)
	var dir: Vector2 = aim.normalized()
	var spd: float = enemy.config.anti_perch_projectile_speed if enemy.config != null else 310.0
	proj.velocity = dir * spd
	proj.radius = 6.5
	proj.hitbox_half_size = Vector2(6.5, 6.5)
	proj.max_travel = maxf(360.0, (enemy.config.anti_perch_range if enemy.config != null else 340.0) + 90.0)
	proj.damage = enemy.config.anti_perch_damage if enemy.config != null else 15.0
	proj.knockback = Vector2(dir.x * 130.0, -70.0)
	proj.tint_color = Color(0.56, 0.96, 0.24, 1.0)
	projectiles.append(proj)
	_queue_rich_event("sfx", origin, proj.tint_color, [0.0, 0.0, "curse_cast"])


func _step_projectiles(
	delta: float,
	players_by_peer: Dictionary,
	combat_states_by_peer: Dictionary,
	defeated_peers: Array[int],
	party_service: PartyService = null
) -> void:
	var space_state: PhysicsDirectSpaceState2D = floor_node.get_world_2d().direct_space_state
	var alive_list: Array[ProjectileBody] = []

	for proj: ProjectileBody in projectiles:
		if not proj.alive:
			continue

		var prev_pos: Vector2 = proj.position
		var prev_vel: Vector2 = proj.velocity
		if proj.gravity > 0.0:
			proj.velocity.y += proj.gravity * delta
			proj.elapsed_time += delta
		var step_vec: Vector2 = ((prev_vel + proj.velocity) * 0.5 * delta) if proj.gravity > 0.0 else (proj.velocity * delta)
		var next_pos: Vector2 = prev_pos + step_vec

		# Solid terrain wall collision ray (hit_from_inside = true + leading edge check for ground waves).
		var probe_end: Vector2 = next_pos
		if proj.is_ground_wave and absf(proj.velocity.x) > 1.0:
			probe_end.x += signf(proj.velocity.x) * proj.hitbox_half_size.x
		var ray: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(prev_pos, probe_end, LAYER_WORLD_SOLID_MASK)
		ray.hit_from_inside = true
		var wall_hit: Dictionary = space_state.intersect_ray(ray)

		# Descending ballistic bombs also detonate cleanly on top of one-way platforms (passing through while ascending!).
		if proj.collide_one_way_descending and proj.velocity.y >= 0.0 and next_pos.y >= prev_pos.y:
			var ow_ray: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(prev_pos, next_pos, LAYER_ONE_WAY_PLATFORM_MASK)
			ow_ray.hit_from_inside = false
			var ow_hit: Dictionary = space_state.intersect_ray(ow_ray)
			if not ow_hit.is_empty():
				var ow_pos: Vector2 = ow_hit["position"] as Vector2
				if prev_pos.y <= ow_pos.y + 3.0:
					if wall_hit.is_empty() or prev_pos.distance_squared_to(ow_pos) < prev_pos.distance_squared_to(wall_hit["position"] as Vector2):
						wall_hit = ow_hit

		if not wall_hit.is_empty():
			var hit_wall_pos: Vector2 = wall_hit["position"] as Vector2
			if not proj.is_enemy:
				var owner_player_w: PlayerController = players_by_peer.get(proj.owner_peer_id, null) as PlayerController
				var owner_cstate_w: PlayerCombatState = combat_states_by_peer.get(proj.owner_peer_id, null) as PlayerCombatState
				var sweep_start_w: Vector2 = proj.spawn_origin if (proj.first_tick and proj.spawn_origin != Vector2.ZERO) else prev_pos
				var hit_rect_w: Rect2 = _build_swept_proj_rect(sweep_start_w, hit_wall_pos, proj.hitbox_half_size)
				var hit_enemy_before_wall: bool = false
				for enemy_w: EnemyController in enemies:
					if not is_instance_valid(enemy_w) or not enemy_w.is_alive():
						continue
					if hit_rect_w.intersects(enemy_w.get_world_aabb()):
						proj.position = hit_wall_pos
						if proj.detonate_as_bomb:
							detonate_shale_blast_bomb_at(proj.owner_peer_id, enemy_w.get_world_aabb().get_center(), owner_cstate_w)
						else:
							_resolve_player_projectile_enemy_hit(proj, enemy_w, owner_player_w, owner_cstate_w, players_by_peer, combat_states_by_peer, party_service)
						hit_enemy_before_wall = true
						break
				if not hit_enemy_before_wall:
					proj.position = hit_wall_pos
					if proj.detonate_as_bomb:
						detonate_shale_blast_bomb_at(proj.owner_peer_id, hit_wall_pos, owner_cstate_w)
					elif proj.splash_radius > 0.0:
						_trigger_projectile_splash(proj, players_by_peer, combat_states_by_peer)
					else:
						_queue_projectile_impact(proj, true)
			else:
				proj.position = hit_wall_pos
				if not proj.is_ground_wave:
					_queue_projectile_impact(proj, true)
			proj.alive = false
			continue

		proj.position = next_pos
		proj.traveled += step_vec.length()
		var expired_flight: bool = (proj.max_flight_time > 0.0 and proj.elapsed_time >= proj.max_flight_time)
		var expired_travel: bool = (proj.max_flight_time <= 0.0 and proj.traveled >= proj.max_travel)
		if expired_flight or expired_travel:
			if proj.detonate_as_bomb:
				var owner_cs_exp: PlayerCombatState = combat_states_by_peer.get(proj.owner_peer_id, null) as PlayerCombatState
				detonate_shale_blast_bomb_at(proj.owner_peer_id, proj.position, owner_cs_exp)
			proj.alive = false
			continue

		var sweep_from: Vector2 = proj.spawn_origin if (not proj.is_enemy and proj.first_tick and proj.spawn_origin != Vector2.ZERO) else prev_pos
		var proj_rect: Rect2 = _build_swept_proj_rect(sweep_from, proj.position, proj.hitbox_half_size) if not proj.is_enemy else Rect2(proj.position - proj.hitbox_half_size, proj.hitbox_half_size * 2.0)
		proj.first_tick = false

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
						_queue_projectile_impact(proj, false)
						proj.alive = false
						break
		else:
			var owner_player: PlayerController = players_by_peer.get(proj.owner_peer_id, null) as PlayerController
			var owner_cstate: PlayerCombatState = combat_states_by_peer.get(proj.owner_peer_id, null) as PlayerCombatState
			for enemy: EnemyController in enemies:
				if not is_instance_valid(enemy) or not enemy.is_alive():
					continue
				if proj_rect.intersects(enemy.get_world_aabb()):
					if proj.detonate_as_bomb:
						detonate_shale_blast_bomb_at(proj.owner_peer_id, proj.position, owner_cstate)
					else:
						_resolve_player_projectile_enemy_hit(proj, enemy, owner_player, owner_cstate, players_by_peer, combat_states_by_peer, party_service)
					proj.alive = false
					break

		if proj.alive:
			alive_list.append(proj)

	projectiles = alive_list


func _trigger_soul_siphon_heal(
	caster_peer_id: int,
	caster_player: PlayerController,
	caster_cstate: PlayerCombatState,
	enemy_center: Vector2,
	heal_amount: float,
	ally_range: float,
	players_by_peer: Dictionary,
	combat_states_by_peer: Dictionary,
	party_service: PartyService
) -> void:
	var party_members: Array[int] = party_service.get_party_members(caster_peer_id) if party_service != null else []
	var targets: Array[int] = [caster_peer_id]
	for member_id: int in party_members:
		if not targets.has(member_id):
			targets.append(member_id)

	var caster_center: Vector2 = caster_player.global_position + Vector2(0.0, -24.0)
	_queue_rich_event("tether", enemy_center, Color(0.56, 0.96, 0.72, 1.0), [caster_center.x, caster_center.y, caster_peer_id, "heal_chime"])

	for tid: int in targets:
		var ally: PlayerController = players_by_peer.get(tid, null) as PlayerController
		var ally_cs: PlayerCombatState = combat_states_by_peer.get(tid, null) as PlayerCombatState
		if not is_instance_valid(ally) or ally.is_ghost or ally_cs == null:
			continue
		if tid != caster_peer_id and caster_player.global_position.distance_to(ally.global_position) > ally_range:
			continue
		var healed: float = ally_cs.apply_heal(heal_amount)
		if healed > 0.0:
			_add_healing_threat(caster_peer_id, tid, healed)
		var label: String = "+%d HP" % int(roundf(healed)) if healed > 0.0 else "FULL HP"
		var ally_center: Vector2 = ally.global_position + Vector2(0.0, -24.0)
		if tid != caster_peer_id:
			_queue_rich_event("tether", caster_center, Color(0.36, 0.98, 0.56, 1.0), [ally_center.x, ally_center.y, caster_peer_id, ""])
		_queue_rich_event("aoe_ring", ally_center, Color(0.36, 0.98, 0.56, 1.0), [24.0, 0.22, caster_peer_id, ""])
		_queue_text(label, ally.global_position + Vector2(0.0, -60.0), Color(0.36, 0.98, 0.54, 1.0), TEXT_STYLE_HEAL)


static func _build_swept_proj_rect(from_pos: Vector2, to_pos: Vector2, half_size: Vector2) -> Rect2:
	var min_x: float = minf(from_pos.x, to_pos.x) - half_size.x
	var min_y: float = minf(from_pos.y, to_pos.y) - half_size.y
	var max_x: float = maxf(from_pos.x, to_pos.x) + half_size.x
	var max_y: float = maxf(from_pos.y, to_pos.y) + half_size.y
	return Rect2(Vector2(min_x, min_y), Vector2(max_x - min_x, max_y - min_y))


func _queue_projectile_impact(proj: ProjectileBody, is_wall_hit: bool) -> void:
	var vdir: Vector2 = proj.velocity.normalized() if proj.velocity.length_squared() > 0.001 else Vector2.RIGHT
	var sfx_id: String = resolve_projectile_impact_sfx(proj.visual_kind, is_wall_hit) if (not proj.is_enemy and is_wall_hit) else ""
	_queue_rich_event("proj_impact", proj.position, proj.tint_color, [
		proj.visual_kind,
		vdir.x,
		vdir.y,
		1 if is_wall_hit else 0,
		proj.owner_peer_id,
		sfx_id,
		proj.splash_radius,
	])


func _resolve_player_projectile_enemy_hit(
	proj: ProjectileBody,
	enemy: EnemyController,
	owner_player: PlayerController,
	owner_cstate: PlayerCombatState,
	players_by_peer: Dictionary,
	combat_states_by_peer: Dictionary,
	party_service: PartyService
) -> void:
	if proj.splash_radius > 0.0:
		_trigger_projectile_splash(proj, players_by_peer, combat_states_by_peer)
	elif owner_player != null and owner_cstate != null:
		_queue_projectile_impact(proj, false)
		var impact_sfx: String = resolve_projectile_impact_sfx(proj.visual_kind, false)
		var hit_ok: bool = _apply_player_hit_to_enemy(proj.owner_peer_id, owner_player, owner_cstate, enemy, proj.damage, proj.knockback, proj.stagger_duration, 1.0, 0.0, proj.is_heavy, impact_sfx, proj.knockback_hitstun_sec, proj.threat_multiplier, proj.applies_status_ids, proj.status_power_mult)
		if hit_ok and proj.siphon_heal_amount > 0.0:
			_trigger_soul_siphon_heal(proj.owner_peer_id, owner_player, owner_cstate, enemy.get_world_aabb().get_center(), proj.siphon_heal_amount, proj.siphon_ally_range, players_by_peer, combat_states_by_peer, party_service)


func _trigger_projectile_splash(
	proj: ProjectileBody,
	players_by_peer: Dictionary,
	combat_states_by_peer: Dictionary
) -> void:
	var splash_sfx: String = "pyroclasm_boom" if proj.skill_id == "wizard_pyroclasm" else "heavy_stagger"
	var splash_tag: String = "molten_splash" if proj.visual_kind == ProjectileBody.VisualKind.PYROCLASM_FIREBALL else ""
	_queue_rich_event("aoe_ring", proj.position, proj.tint_color, [proj.splash_radius, 0.34, proj.owner_peer_id, splash_sfx, splash_tag])
	_queue_projectile_impact(proj, false)
	var owner_player: PlayerController = players_by_peer.get(proj.owner_peer_id, null) as PlayerController
	var owner_cstate: PlayerCombatState = combat_states_by_peer.get(proj.owner_peer_id, null) as PlayerCombatState
	if owner_player == null or owner_cstate == null:
		return
	for enemy: EnemyController in enemies:
		if not is_instance_valid(enemy) or not enemy.is_alive():
			continue
		if proj.position.distance_to(enemy.get_world_aabb().get_center()) <= proj.splash_radius + 14.0:
			_apply_player_hit_to_enemy(proj.owner_peer_id, owner_player, owner_cstate, enemy, proj.damage, proj.knockback, proj.stagger_duration, 1.0, 0.0, true, splash_sfx, proj.knockback_hitstun_sec, proj.threat_multiplier, proj.applies_status_ids, proj.status_power_mult)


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
		if enemy.ai_state == EnemyController.AIState.ATTACK and (
			enemy.config.attack_type == MobConfig.MobAttackType.TELEGRAPHED_CHARGE
			or enemy.config.attack_type == MobConfig.MobAttackType.FLYING_SWOOP
			or enemy.config.attack_type == MobConfig.MobAttackType.COIL_LEAP_STRIKE
		):
			continue
		var enemy_rect: Rect2 = enemy.get_world_aabb()
		for peer_val: Variant in players_by_peer.keys():
			var peer_id: int = int(peer_val)
			var player: PlayerController = players_by_peer[peer_id] as PlayerController
			var cstate: PlayerCombatState = combat_states_by_peer.get(peer_id, null) as PlayerCombatState
			if not is_instance_valid(player) or player.is_ghost or cstate == null:
				continue
			if cstate.has_bump_immunity() or cstate.is_stealthed():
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
	hitstun_sec: float = 0.22,
	threat_mult: float = 1.0,
	applies_status_ids: Array[String] = [],
	status_power_mult: float = 1.0,
	weapon_type_int: int = 0
) -> bool:
	combat_state.enter_combat()
	var res: Dictionary = enemy.apply_hit(damage, knockback, stagger, slow_mult, slow_sec, peer_id, player.global_position, hitstun_sec, threat_mult)
	var outcome: String = str(res.get("outcome", ""))
	var text_pos: Vector2 = enemy.global_position + Vector2(0.0, -enemy.config.collider_size.y - 12.0)

	if outcome == "evade":
		_queue_text("EVADE", text_pos, Color(0.85, 0.85, 0.92, 1.0), TEXT_STYLE_INFO)
		return false
	elif outcome == "hit":
		if enemy.is_alive():
			for eid: String in applies_status_ids:
				var scfg: StatusEffectConfig = StatusEffectRegistry.get_effect(eid)
				if scfg != null:
					enemy.apply_status_effect(scfg, peer_id, status_power_mult)
					if scfg.damage_taken_multiplier > 1.01:
						_queue_text("FRAIL (+20%)", text_pos + Vector2(0.0, -16.0), scfg.badge_color, TEXT_STYLE_INFO)
					elif scfg.move_speed_multiplier < 0.99 and not scfg.is_root:
						_queue_text("CHILLED", text_pos + Vector2(0.0, -14.0), scfg.badge_color, TEXT_STYLE_INFO)

		var did_stagger: bool = bool(res.get("staggered", false))
		var heavy_impact: bool = is_heavy or did_stagger
		var dir_x: float = 1.0 if enemy.global_position.x >= player.global_position.x else -1.0
		var impact_pos: Vector2 = enemy.get_world_aabb().get_center()
		var impact_color: Color = Color(1.0, 0.72, 0.24, 1.0) if heavy_impact else Color(1.0, 0.94, 0.65, 1.0)
		var final_sfx: String = "heavy_stagger" if (did_stagger and hit_sfx == "sword_hit") else hit_sfx
		_queue_rich_event("hit_impact", impact_pos, impact_color, [dir_x, 1 if heavy_impact else 0, 1, enemy.mob_uid, peer_id, final_sfx, weapon_type_int])

		var num_color: Color = Color(1.0, 0.82, 0.26, 1.0) if heavy_impact else Color(1.0, 0.94, 0.62, 1.0)
		_queue_text("%d" % int(roundf(float(res["damage"]))), text_pos, num_color, TEXT_STYLE_HEAVY if heavy_impact else TEXT_STYLE_BASIC)
		if did_stagger:
			_queue_text("STAGGER!", text_pos + Vector2(0.0, -16.0), Color(1.0, 0.62, 0.22, 1.0), TEXT_STYLE_HEAVY)
		if slow_sec > 0.0 and slow_mult < 1.0:
			_queue_text("SLOWED", text_pos + Vector2(0.0, -14.0), Color(0.55, 0.92, 1.0, 1.0), TEXT_STYLE_INFO)
		if bool(res.get("killed", false)):
			_record_enemy_kill(enemy)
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
	is_bump: bool = false,
	apply_status_id: String = ""
) -> void:
	var res: Dictionary = combat_state.apply_incoming_damage(raw_damage, source_pos, player, raw_knockback)
	if bool(res.get("fishing_interrupted", false)) and not pending_fishing_interrupts.has(peer_id):
		pending_fishing_interrupts.append(peer_id)
	if bool(res.get("craft_interrupted", false)) and not pending_craft_interrupts.has(peer_id):
		pending_craft_interrupts.append(peer_id)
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

	if (outcome == "hit" or outcome == "absorb") and not apply_status_id.is_empty() and not bool(res.get("died", false)):
		var scfg: StatusEffectConfig = StatusEffectRegistry.get_effect(apply_status_id)
		if scfg != null:
			var src_uid: int = attacker_enemy.mob_uid if is_instance_valid(attacker_enemy) else 0
			combat_state.status_effects.apply_effect(scfg, -src_uid, false, 1.0)
			_queue_text("%s!" % scfg.display_name.to_upper(), text_pos + Vector2(0.0, -16.0), scfg.badge_color, TEXT_STYLE_INFO)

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


func export_trap_packets() -> Array:
	var packets: Array = []
	for trap: TrapBody in traps:
		if trap.alive:
			packets.append(trap.to_snapshot().to_packet())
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


func consume_pending_fishing_interrupts() -> Array[int]:
	var out: Array[int] = pending_fishing_interrupts.duplicate()
	pending_fishing_interrupts.clear()
	return out


func consume_pending_craft_interrupts() -> Array[int]:
	var out: Array[int] = pending_craft_interrupts.duplicate()
	pending_craft_interrupts.clear()
	return out


## Shared pure static helper: true if world_pos sits inside a floor's central Safe Hub bounds.
static func is_point_in_safe_hub(floor_scene: FloorBase, world_pos: Vector2, dungeon_mode: bool = false) -> bool:
	if dungeon_mode or floor_scene == null or not floor_scene.has_central_hub:
		return false
	return floor_scene.is_in_hub_bounds(world_pos.x)


## Shared deterministic parabolic launch solver used identically by client preview & server bomb spawn (Slice 0.25).
## Guardrail #3: Resolves throw facing BEFORE computing throwing-hand launch origin.
static func compute_ballistic_launch(
	feet_pos: Vector2,
	raw_target: Vector2,
	max_range_px: float = BOMB_DEFAULT_RANGE_PX,
	race_weapon_offset: Vector2i = Vector2i.ZERO,
	default_facing: int = 1
) -> Dictionary:
	var dx: float = raw_target.x - feet_pos.x
	var throw_facing: int = (1 if dx >= 0.0 else -1) if absf(dx) > 2.0 else (1 if default_facing >= 0 else -1)
	var shoulder_pos: Vector2 = feet_pos + Vector2(0.0, -24.0 + float(race_weapon_offset.y))
	var start_pos: Vector2 = feet_pos + Vector2(
		float(throw_facing) * (12.0 + float(race_weapon_offset.x)),
		-24.0 + float(race_weapon_offset.y)
	)
	var eff_range: float = max_range_px if max_range_px > 10.0 else BOMB_DEFAULT_RANGE_PX
	var to_target: Vector2 = raw_target - shoulder_pos
	var clamped_target: Vector2 = shoulder_pos + to_target.limit_length(eff_range)
	var dist: float = start_pos.distance_to(clamped_target)
	var flight_time: float = clampf(0.24 + dist / 520.0, 0.24, 0.68)
	var vx: float = (clamped_target.x - start_pos.x) / flight_time
	var vy: float = (clamped_target.y - start_pos.y - 0.5 * BOMB_GRAVITY * flight_time * flight_time) / flight_time
	return {
		"facing": throw_facing,
		"shoulder_pos": shoulder_pos,
		"start_pos": start_pos,
		"target_pos": clamped_target,
		"velocity": Vector2(vx, vy),
		"flight_time": flight_time,
	}


## Shared client/server ground placement validator for Prism Signal Flare & Clockwork Decoy (Slice 0.25).
## Checks range clamping, solid/one-way ground snap, solid-wall LOS, and Safe Hub exclusion.
static func validate_ground_place_target(
	floor_scene: FloorBase,
	space_state: PhysicsDirectSpaceState2D,
	feet_pos: Vector2,
	raw_target: Vector2,
	max_range_px: float = GROUND_PLACE_DEFAULT_RANGE_PX,
	dungeon_mode: bool = false,
	is_arena_sealed: bool = false,
	default_facing: int = 1
) -> Dictionary:
	var dx: float = raw_target.x - feet_pos.x
	var face_dir: int = (1 if dx >= 0.0 else -1) if absf(dx) > 2.0 else (1 if default_facing >= 0 else -1)
	var origin_center: Vector2 = feet_pos + Vector2(0.0, -24.0)
	var eff_range: float = max_range_px if max_range_px > 10.0 else GROUND_PLACE_DEFAULT_RANGE_PX
	var clamped: Vector2 = origin_center + (raw_target - origin_center).limit_length(eff_range)
	if floor_scene == null or space_state == null:
		return {"ok": false, "position": clamped, "facing": face_dir, "reason": "Invalid zone"}

	# Clamp inside horizontal floor bounds & sealed dungeon arena barrier.
	var bounds: Vector2 = floor_scene.get_horizontal_bounds()
	var min_x: float = bounds.x + 14.0
	if dungeon_mode and is_arena_sealed and feet_pos.x >= floor_scene.arena_barrier_x:
		min_x = maxf(min_x, floor_scene.arena_barrier_x + 20.0)
	clamped.x = clampf(clamped.x, min_x, bounds.y - 14.0)

	# Snap downward onto solid or one-way floor surface.
	var snap_from: Vector2 = clamped + Vector2(0.0, -18.0)
	var snap_to: Vector2 = clamped + Vector2(0.0, GROUND_PLACE_SNAP_MAX_DROP_PX)
	var snap_ray: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(snap_from, snap_to, LAYER_TRAP_SURFACE_MASK)
	snap_ray.hit_from_inside = false
	var snap_hit: Dictionary = space_state.intersect_ray(snap_ray)
	if snap_hit.is_empty():
		return {"ok": false, "position": clamped, "facing": face_dir, "reason": "No solid ground"}

	var snapped: Vector2 = snap_hit["position"] as Vector2
	snapped.x = clampf(snapped.x, min_x, bounds.y - 14.0)
	if origin_center.distance_to(snapped) > eff_range + 48.0:
		return {"ok": false, "position": snapped, "facing": face_dir, "reason": "Out of range"}

	# Verify unobstructed line-of-sight against solid walls (one-way platforms OK).
	var los_ray: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(origin_center, snapped + Vector2(0.0, -10.0), LAYER_WORLD_SOLID_MASK)
	los_ray.hit_from_inside = true
	var los_hit: Dictionary = space_state.intersect_ray(los_ray)
	if not los_hit.is_empty():
		return {"ok": false, "position": snapped, "facing": face_dir, "reason": "Blocked by wall"}

	# Reject placement if caster OR target sits inside a non-dungeon Safe Hub.
	if is_point_in_safe_hub(floor_scene, feet_pos, dungeon_mode) or is_point_in_safe_hub(floor_scene, snapped, dungeon_mode):
		return {"ok": false, "position": snapped, "facing": face_dir, "reason": "Safe Zone Hub"}

	return {"ok": true, "position": snapped, "facing": face_dir, "reason": ""}


## Authoritative parabolic Shale Blast Bomb launch (Slice 0.25).
## Guardrail #3: Snaps facing before hand origin and guards shoulder->hand against flush thin walls.
func launch_shale_blast_bomb(
	peer_id: int,
	player: PlayerController,
	cstate: PlayerCombatState,
	raw_target: Vector2,
	max_range_px: float = BOMB_DEFAULT_RANGE_PX
) -> ProjectileBody:
	if player == null or cstate == null or floor_node == null:
		return null
	var race_cfg: RaceConfig = RaceRegistry.get_race(cstate.race_id)
	var race_off: Vector2i = race_cfg.get_slot_offset("weapon") if race_cfg != null else Vector2i.ZERO
	var launch: Dictionary = compute_ballistic_launch(player.global_position, raw_target, max_range_px, race_off, player.facing)
	var throw_facing: int = int(launch["facing"])
	var shoulder_pos: Vector2 = launch["shoulder_pos"] as Vector2
	var start_pos: Vector2 = launch["start_pos"] as Vector2
	var launch_vel: Vector2 = launch["velocity"] as Vector2
	var flight_time: float = float(launch["flight_time"])

	player.lock_attack_facing(throw_facing, 0.16)
	_queue_rich_event("gadget_throw", start_pos, Color(1.0, 0.62, 0.24, 1.0), [peer_id, throw_facing])

	# Guardrail #3: Thin-wall launch guard — if player stands flush against a 32 px solid wall,
	# detonate cleanly on the wall face instead of spawning inside or tunneling through the wall.
	var space_state: PhysicsDirectSpaceState2D = floor_node.get_world_2d().direct_space_state
	var clear_ray: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(shoulder_pos, start_pos, LAYER_WORLD_SOLID_MASK)
	clear_ray.hit_from_inside = true
	var clear_hit: Dictionary = space_state.intersect_ray(clear_ray)
	if not clear_hit.is_empty():
		var impact_face: Vector2 = (clear_hit["position"] as Vector2) - Vector2(float(throw_facing) * 2.0, 0.0)
		detonate_shale_blast_bomb_at(peer_id, impact_face, cstate)
		return null

	var proj: ProjectileBody = ProjectileBody.new()
	proj.proj_uid = _next_proj_uid
	_next_proj_uid += 1
	proj.owner_peer_id = peer_id
	proj.is_enemy = false
	proj.is_ground_wave = false
	proj.visual_kind = ProjectileBody.VisualKind.TINKER_BOMB
	proj.position = start_pos
	proj.spawn_origin = shoulder_pos
	proj.velocity = launch_vel
	proj.gravity = BOMB_GRAVITY
	proj.elapsed_time = 0.0
	proj.max_flight_time = flight_time + 0.04
	proj.collide_one_way_descending = true
	proj.detonate_as_bomb = true
	proj.radius = 7.0
	proj.hitbox_half_size = Vector2(7.0, 7.0)
	proj.max_travel = 960.0
	proj.damage = BLAST_BOMB_DAMAGE
	proj.stagger_duration = BLAST_BOMB_STAGGER_SEC
	proj.splash_radius = BLAST_BOMB_RADIUS_PX
	proj.is_heavy = true
	proj.tint_color = Color(1.0, 0.56, 0.22, 1.0)
	projectiles.append(proj)
	return proj


func detonate_shale_blast_bomb_at(
	peer_id: int,
	center: Vector2,
	cstate: PlayerCombatState
) -> Dictionary:
	if is_point_in_safe_hub(floor_node, center, is_dungeon):
		_queue_rich_event("aoe_ring", center, Color(0.68, 0.72, 0.80, 0.75), [22.0, 0.22, peer_id, "mantle_scuff"])
		return {"ok": false, "hits": 0, "safe_hub_dud": true}
	_queue_rich_event("bomb_explosion", center, Color(1.0, 0.56, 0.22, 1.0), [BLAST_BOMB_RADIUS_PX, 0.34, peer_id, "bomb_pop"])
	_queue_text("BLAST BOMB!", center + Vector2(0.0, -26.0), Color(1.0, 0.68, 0.28, 1.0), TEXT_STYLE_HEAVY)
	var hits: int = 0
	var threat_mult: float = cstate.get_threat_multiplier() if cstate != null else 1.0
	for enemy: EnemyController in enemies:
		if not is_instance_valid(enemy) or not enemy.is_alive() or enemy.is_evading():
			continue
		if center.distance_to(enemy.get_world_aabb().get_center()) <= BLAST_BOMB_RADIUS_PX + 16.0:
			var push_dir: float = 1.0 if enemy.global_position.x >= center.x else -1.0
			var res: Dictionary = enemy.apply_hit(
				BLAST_BOMB_DAMAGE,
				Vector2(push_dir * 210.0, -105.0),
				BLAST_BOMB_STAGGER_SEC,
				1.0,
				0.0,
				peer_id,
				center,
				0.24,
				threat_mult
			)
			if str(res.get("outcome", "")) == "hit":
				hits += 1
				if cstate != null:
					cstate.enter_combat()
				var epos: Vector2 = enemy.global_position + Vector2(0.0, -enemy.config.collider_size.y - 12.0)
				_queue_text("%d" % int(roundf(float(res["damage"]))), epos, Color(1.0, 0.62, 0.24, 1.0), TEXT_STYLE_HEAVY)
				if bool(res.get("staggered", false)):
					_queue_text("STAGGERED!", epos + Vector2(0.0, -16.0), Color(1.0, 0.86, 0.34, 1.0), TEXT_STYLE_INFO)
				if bool(res.get("killed", false)):
					_record_enemy_kill(enemy)
	return {"ok": true, "hits": hits}


## Preserved direct detonation helper (called by Slice 0.23 regression test).
func execute_shale_blast_bomb(
	peer_id: int,
	player: PlayerController,
	cstate: PlayerCombatState
) -> Dictionary:
	if player == null or cstate == null:
		return {"ok": false, "hits": 0}
	var center: Vector2 = player.global_position + Vector2(float(player.facing) * 44.0, -20.0)
	return detonate_shale_blast_bomb_at(peer_id, center, cstate)


func deploy_prism_signal_flare(peer_id: int, feet_pos: Vector2, hand_origin: Vector2 = Vector2.ZERO, exact_pos: bool = false) -> ActiveGadget:
	var g: ActiveGadget = ActiveGadget.new()
	g.gadget_uid = _next_gadget_uid
	_next_gadget_uid += 1
	g.kind = "flare"
	g.owner_peer_id = peer_id
	g.position = feet_pos if exact_pos else snap_corpse_to_ground(feet_pos)
	g.remaining_sec = PRISM_FLARE_DURATION_SEC
	g.max_duration_sec = PRISM_FLARE_DURATION_SEC
	g.hp = 1.0
	g.max_hp = 1.0
	g.radius = PRISM_FLARE_RADIUS_PX
	active_gadgets.append(g)
	active_gadgets_dirty = true
	if hand_origin != Vector2.ZERO:
		var throw_dir: int = 1 if g.position.x >= hand_origin.x else -1
		_queue_rich_event("gadget_throw", hand_origin, Color(0.82, 0.56, 1.0, 1.0), [peer_id, throw_dir])
		_queue_rich_event("gadget_toss", hand_origin, Color(0.82, 0.56, 1.0, 1.0), [g.position.x, g.position.y, peer_id])
	_queue_rich_event("aoe_ring", g.position + Vector2(0.0, -12.0), Color(0.76, 0.48, 1.0, 1.0), [42.0, 0.32, peer_id, "barrier_chime"])
	_queue_text("SIGNAL FLARE (+5% DMG)", g.position + Vector2(0.0, -40.0), Color(0.84, 0.62, 1.0, 1.0), TEXT_STYLE_INFO)
	return g


func deploy_clockwork_decoy(peer_id: int, feet_pos: Vector2, facing_dir: int = 1, hand_origin: Vector2 = Vector2.ZERO, exact_pos: bool = false) -> ActiveGadget:
	var g: ActiveGadget = ActiveGadget.new()
	g.gadget_uid = _next_gadget_uid
	_next_gadget_uid += 1
	g.kind = "decoy"
	g.owner_peer_id = peer_id
	g.position = feet_pos if exact_pos else snap_corpse_to_ground(feet_pos + Vector2(float(facing_dir) * 24.0, 0.0))
	g.remaining_sec = CLOCKWORK_DECOY_DURATION_SEC
	g.max_duration_sec = CLOCKWORK_DECOY_DURATION_SEC
	g.hp = CLOCKWORK_DECOY_HP
	g.max_hp = CLOCKWORK_DECOY_HP
	g.radius = CLOCKWORK_DECOY_TAUNT_RADIUS_PX
	active_gadgets.append(g)
	active_gadgets_dirty = true
	if hand_origin != Vector2.ZERO:
		var throw_dir: int = 1 if g.position.x >= hand_origin.x else -1
		_queue_rich_event("gadget_throw", hand_origin, Color(0.98, 0.76, 0.32, 1.0), [peer_id, throw_dir])
		_queue_rich_event("gadget_toss", hand_origin, Color(0.98, 0.76, 0.32, 1.0), [g.position.x, g.position.y, peer_id])
	_queue_rich_event("aoe_ring", g.position + Vector2(0.0, -16.0), Color(0.98, 0.76, 0.32, 1.0), [36.0, 0.28, peer_id, "trap_place"])
	_queue_text("CLOCKWORK DECOY!", g.position + Vector2(0.0, -44.0), Color(1.0, 0.82, 0.36, 1.0), TEXT_STYLE_INFO)
	_bind_enemies_to_decoy(g)
	return g


func _bind_enemies_to_decoy(decoy: ActiveGadget) -> int:
	var bound: int = 0
	for enemy: EnemyController in enemies:
		if not is_instance_valid(enemy) or not enemy.is_alive() or enemy.is_evading():
			continue
		# Guardrail #4: Bosses are strictly immune to Clockwork Decoy!
		if enemy.config == null or enemy.config.is_boss:
			continue
		if enemy.global_position.distance_to(decoy.position) <= decoy.radius:
			if enemy.set_decoy_target(decoy.gadget_uid, decoy.position):
				bound += 1
	return bound


func _clear_decoy_from_all_enemies(decoy_uid: int) -> void:
	for enemy: EnemyController in enemies:
		if is_instance_valid(enemy):
			enemy.clear_decoy_target(decoy_uid)


func _damage_decoy(decoy_uid: int, raw_damage: float) -> void:
	for g: ActiveGadget in active_gadgets:
		if g != null and g.kind == "decoy" and g.gadget_uid == decoy_uid and g.hp > 0.0:
			var dmg: float = maxf(1.0, roundf(raw_damage))
			g.hp = maxf(0.0, g.hp - dmg)
			active_gadgets_dirty = true
			_queue_text("-%d" % int(dmg), g.position + Vector2(0.0, -34.0), Color(0.96, 0.76, 0.36, 1.0), TEXT_STYLE_BASIC)
			if g.hp <= 0.0:
				_clear_decoy_from_all_enemies(g.gadget_uid)
				_queue_rich_event("aoe_ring", g.position + Vector2(0.0, -14.0), Color(0.96, 0.62, 0.28, 1.0), [30.0, 0.24, g.owner_peer_id, "trap_snap"])
				_queue_text("DECOY SHATTERED!", g.position + Vector2(0.0, -48.0), Color(0.98, 0.66, 0.32, 1.0), TEXT_STYLE_INFO)
			break


func _step_active_gadgets(
	delta: float,
	players_by_peer: Dictionary,
	combat_states_by_peer: Dictionary
) -> void:
	# Strictly reset & recompute non-stacking Prism Signal Flare aura (+5% damage) every physics tick.
	for cs_val: Variant in combat_states_by_peer.values():
		var cs: PlayerCombatState = cs_val as PlayerCombatState
		if cs != null:
			cs.prism_flare_aura_active = false

	if active_gadgets.is_empty():
		return

	var kept: Array[ActiveGadget] = []
	var changed: bool = false
	for g: ActiveGadget in active_gadgets:
		if g == null:
			changed = true
			continue
		g.remaining_sec -= delta
		if g.remaining_sec <= 0.0 or (g.kind == "decoy" and g.hp <= 0.0):
			if g.kind == "decoy":
				_clear_decoy_from_all_enemies(g.gadget_uid)
			changed = true
			continue

		if g.kind == "flare":
			for pid_val: Variant in players_by_peer.keys():
				var p: PlayerController = players_by_peer[pid_val] as PlayerController
				var cs: PlayerCombatState = combat_states_by_peer.get(pid_val, null) as PlayerCombatState
				if is_instance_valid(p) and not p.is_ghost and cs != null:
					if p.global_position.distance_to(g.position) <= g.radius:
						cs.prism_flare_aura_active = true
		elif g.kind == "decoy":
			_bind_enemies_to_decoy(g)
		kept.append(g)

	if changed:
		active_gadgets = kept
		active_gadgets_dirty = true


func export_active_gadgets_packet() -> Array:
	var out: Array = []
	for g: ActiveGadget in active_gadgets:
		if g == null or g.remaining_sec <= 0.0:
			continue
		if g.kind == "decoy" and g.hp <= 0.0:
			continue
		out.append([
			g.gadget_uid,
			g.kind,
			g.position.x,
			g.position.y,
			g.remaining_sec,
			g.max_duration_sec,
			g.hp,
			g.max_hp,
			g.radius,
		])
	return out


func queue_sfx_ring(world_pos: Vector2, color: Color, radius: float, duration: float, actor_peer_id: int, sfx_id: String) -> void:
	_queue_rich_event("aoe_ring", world_pos, color, [radius, duration, actor_peer_id, sfx_id])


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

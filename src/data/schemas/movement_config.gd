class_name MovementConfig
extends Resource
## Tunable physics and traversal constants for a character controller.
## Stored as .tres data resources so stats are never hardcoded in controller scripts
## and racial/class overrides (e.g., Bandit dodge distance/cooldown) stay data-driven.

@export_group("Horizontal Movement")
@export var walk_speed: float = 165.0
@export var run_speed: float = 255.0
@export var crouch_speed: float = 95.0
@export var ground_acceleration: float = 1800.0
@export var ground_deceleration: float = 2000.0
@export var air_acceleration: float = 1200.0
@export var air_deceleration: float = 650.0
@export var auto_run_delay: float = 2.0
## Optional distance threshold (in px) alongside auto_run_delay. Set to 0.0 to use time only.
@export var auto_run_distance: float = 0.0

@export_group("Jump & Gravity")
@export var jump_velocity: float = -540.0
@export var jump_cut_multiplier: float = 0.5
@export var gravity: float = 1350.0
@export var fall_gravity_multiplier: float = 1.25
@export var max_fall_speed: float = 680.0
@export var coyote_time: float = 0.10
@export var jump_buffer_time: float = 0.12

@export_group("One-Way Drop Through")
@export var drop_through_duration: float = 0.20
@export var drop_through_nudge_velocity: float = 60.0

@export_group("Ledge Mantle (Foot-Anchored)")
## Forward distance from player center (in px) where the downward ledge surface ray probes.
@export var ledge_probe_distance: float = 20.0
## Minimum ledge top height measured upward from the player's feet (in px).
@export var ledge_min_height_from_feet: float = 16.0
## Maximum ledge top height measured upward from the player's feet (in px).
@export var ledge_max_height_from_feet: float = 56.0
## Overhead horizontal clearance ray height measured upward from the player's feet (in px).
@export var ledge_clearance_height_from_feet: float = 60.0
## Timed Space press buffer window (in seconds) while airborne to trigger a ledge mantle.
@export var mantle_input_window: float = 0.16
## Duration (in seconds) of the vault interpolation onto the ledge top.
@export var mantle_duration: float = 0.16
## Forward snap offset (in px) applied when landing on the ledge top.
@export var mantle_forward_offset: float = 18.0
## Brief lockout (in seconds) after initial jump takeoff so takeoff Space never auto-mantles.
@export var mantle_post_jump_lockout: float = 0.08

@export_group("Ladder Climbing")
@export var climb_speed: float = 145.0
@export var climb_horizontal_speed: float = 75.0
@export var ladder_center_snap_speed: float = 12.0
@export var ladder_jump_multiplier: float = 0.85
@export var ladder_regrab_cooldown: float = 0.22

@export_group("Dodge Roll")
@export var allow_air_dodge: bool = false
@export var dodge_speed: float = 380.0
@export var dodge_duration: float = 0.26
@export var dodge_cooldown: float = 1.10
## Portion of dodge_duration during which the player counts as dodge-invulnerable.
@export var dodge_iframe_duration: float = 0.22

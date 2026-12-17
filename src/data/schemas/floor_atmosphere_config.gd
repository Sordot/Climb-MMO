class_name FloorAtmosphereConfig
extends Resource
## Data-driven "Plato's Cave" lighting, parallax cavern silhouette, and ambience preset (Slice 0.6b).
## Referenced by FloorConfig.atmosphere so each floor defines its own mood with zero hardcoded checks.

@export var ambient_color: Color = Color(0.42, 0.45, 0.54, 1.0)
@export var backdrop_color: Color = Color(0.08, 0.09, 0.13, 1.0)

@export_group("Personal Player Lantern (Balanced for 3-Player Groups)")
@export var player_lantern_color: Color = Color(1.0, 0.84, 0.62, 1.0)
@export var local_lantern_energy: float = 0.42
@export var remote_lantern_energy: float = 0.24
@export var player_lantern_scale: float = 2.6

@export_group("Environmental Braziers & Boss Arena Lights")
@export var brazier_positions: Array[Vector2] = []
@export var brazier_color: Color = Color(1.0, 0.64, 0.26, 1.0)
@export var brazier_energy: float = 0.82
@export var brazier_scale: float = 3.2
@export var brazier_flicker_amp: float = 0.09
@export var brazier_base_sheet_path: String = ""
@export var brazier_flame_sheet_path: String = ""
@export var boss_brazier_positions: Array[Vector2] = []
@export var boss_phase2_color: Color = Color(0.95, 0.24, 0.72, 1.0)

@export_group("Parallax Cavern Silhouettes & Motes")
@export var parallax_far_color: Color = Color(0.11, 0.13, 0.19, 1.0)
@export var parallax_mid_color: Color = Color(0.15, 0.18, 0.25, 1.0)
@export var parallax_far_texture_path: String = ""
@export var parallax_mid_texture_path: String = ""
@export var mote_color: Color = Color(0.75, 0.86, 1.0, 0.42)
@export var cavern_seed: int = 101

@export_group("Looping Ambience IDs")
@export var ambience_hub_id: String = "sanctuary"
@export var ambience_wild_id: String = "depths"

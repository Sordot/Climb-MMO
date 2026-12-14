class_name FloorConfig
extends Resource
## Data-driven configuration for a discrete tower floor (Phase 0).
## Keeps level gates, wing caps, phasing thresholds, and scene paths out of scripts.

@export var floor_id: String = "floor_01"
@export var display_name: String = "Floor 1"
@export var min_level: int = 1
@export var max_players_per_wing: int = 1
@export_file("*.tscn") var scene_path: String = ""
@export var has_hub_phasing: bool = true
@export var phase_threshold_x: float = 0.0
@export var phase_hysteresis_px: float = 16.0

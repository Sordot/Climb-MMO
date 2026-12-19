class_name LoreLandmarkConfig
extends Resource
## Data-driven inspectable world landmark / lore tablet definition (Slice 0.14).
## Opens inside NpcDialoguePanel's read-only lore mode and grants one-time Discovery XP.

@export var landmark_id: String = "f1_sanctuary_waystone"
@export var title: String = "Sanctuary Expedition Waystone"
@export var short_label: String = ""
@export var subtitle: String = "Ancient Marker · Floor 1"
@export_multiline var lore_body: String = ""
@export var discovery_xp: int = 35
@export var base_texture_path: String = "res://assets/sprites/props/landmark_waystone.png"
@export var glow_texture_path: String = "res://assets/sprites/props/landmark_waystone_glow.png"
@export var halo_color: Color = Color(0.42, 0.86, 1.0, 1.0)
@export var sprite_offset: Vector2 = Vector2(0.0, -24.0)
@export var interact_radius: float = 56.0

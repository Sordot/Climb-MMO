class_name MobSpawnMarker
extends Marker2D
## Authoritative enemy camp marker placed on a FloorBase.
## Activated by CombatZoneRuntime ONLY inside Combat Wing layers (layer_id != "hub").

@export var mob_config: MobConfig

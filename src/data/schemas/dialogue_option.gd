class_name DialogueOption
extends Resource
## Clickable branching dialogue / service option inside a DialogueNode (Slice 0.13).

@export var label: String = ""
@export var next_node_id: String = ""
## Optional server-validated NPC service action: "", "OPEN_VENDOR", or "OPEN_BANK".
@export var service_action: String = ""

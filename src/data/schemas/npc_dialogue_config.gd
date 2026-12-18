class_name NpcDialogueConfig
extends Resource
## Data-driven branching dialogue definition for a Sanctuary / Floor NPC (Slice 0.13).

@export var npc_id: String = ""
@export var display_name: String = ""
@export var subtitle: String = ""
@export var greeting_node_id: String = "root"
@export var nodes: Array[DialogueNode] = []


func get_node_by_id(node_id: String) -> DialogueNode:
	var target: String = node_id if not node_id.is_empty() else greeting_node_id
	for n: DialogueNode in nodes:
		if n != null and n.node_id == target:
			return n
	if not nodes.is_empty():
		return nodes[0]
	return null

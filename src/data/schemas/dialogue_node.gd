class_name DialogueNode
extends Resource
## Single branching dialogue node inside an NpcDialogueConfig (Slice 0.13).

@export var node_id: String = "root"
@export_multiline var body_text: String = ""
@export var options: Array[DialogueOption] = []

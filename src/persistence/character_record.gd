class_name CharacterRecord
extends RefCounted
## Persisted character state model for Phase 0 (behind CharacterRepository).

const MAX_PHASE_0_LEVEL: int = 10

var character_id: String = ""
var class_id: String = "knight"
var level: int = 1
var floor_id: String = "floor_01"
var spawn_id: String = "center"


func duplicate_record() -> CharacterRecord:
	var copy: CharacterRecord = CharacterRecord.new()
	copy.character_id = character_id
	copy.class_id = class_id
	copy.level = level
	copy.floor_id = floor_id
	copy.spawn_id = spawn_id
	return copy

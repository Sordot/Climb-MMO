class_name CharacterRepository
extends RefCounted
## Persistence interface for character state.
## Phase 0 uses InMemoryCharacterRepository; PostgreSQL can be dropped in later without
## modifying gameplay or networking code.


func load_or_create(_character_id: String) -> CharacterRecord:
	push_error("CharacterRepository.load_or_create() must be overridden.")
	return CharacterRecord.new()


func save(_record: CharacterRecord) -> void:
	push_error("CharacterRepository.save() must be overridden.")

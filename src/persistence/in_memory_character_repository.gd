class_name InMemoryCharacterRepository
extends CharacterRepository
## Phase 0 in-memory character repository implementation.

var _records: Dictionary = {}


func load_or_create(character_id: String) -> CharacterRecord:
	if _records.has(character_id):
		var existing: CharacterRecord = _records[character_id] as CharacterRecord
		return existing.duplicate_record()

	var created: CharacterRecord = CharacterRecord.new()
	created.character_id = character_id
	created.class_id = "knight"
	created.level = 1
	created.xp = 0
	created.gold = 25
	created.floor_id = "floor_01"
	created.spawn_id = "center"

	# Equip starter gear and grant 2 Health Potions so durability/repair and consumables are immediately testable.
	InventoryService.grant_starter_kit(created)

	_records[character_id] = created.duplicate_record()
	return created


func save(record: CharacterRecord) -> void:
	if record == null or record.character_id.is_empty():
		return
	_records[record.character_id] = record.duplicate_record()

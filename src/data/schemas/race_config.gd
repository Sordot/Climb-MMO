class_name RaceConfig
extends Resource
## Data-driven playable race visual configuration (Slice 0.12).
## All 5 races share the canonical 48x48 / 26-frame / 9-tag animation spec and exact
## foot anchor (x=24, y=47), reusing 100% of existing gear sheets via integer pixel offsets.

@export var race_id: String = "human"
@export var display_name: String = "Human"
## Canonical compatible class IDs for this race (order defines default fallback class at index 0).
@export var allowed_classes: PackedStringArray = PackedStringArray(["knight", "wizard", "monk", "bandit"])

@export_group("Sprite Sheets (48x48, 26 frames, 9 tags)")
@export var body_sheet_path: String = "res://assets/sprites/characters/sheets/human_body.png"
## Renders strictly behind body (e.g., flowing back hair, braided mane, cloak tail).
@export var back_accent_sheet_path: String = ""
## Renders strictly above helm (e.g., Elf/Goblin ears, Dwarf braided beard, Orc tusks/brow).
@export var head_accent_sheet_path: String = ""

@export_group("Per-Slot Integer Pixel Offsets (Facing Right; X Mirrors on Left)")
@export var helm_offset: Vector2i = Vector2i.ZERO
@export var chest_offset: Vector2i = Vector2i.ZERO
@export var legs_offset: Vector2i = Vector2i.ZERO
@export var boots_offset: Vector2i = Vector2i.ZERO
@export var weapon_offset: Vector2i = Vector2i.ZERO
@export var offhand_offset: Vector2i = Vector2i.ZERO


func get_slot_offset(slot_key: String) -> Vector2i:
	match slot_key:
		"helm":
			return helm_offset
		"chest":
			return chest_offset
		"legs":
			return legs_offset
		"boots":
			return boots_offset
		"weapon":
			return weapon_offset
		"offhand":
			return offhand_offset
		_:
			return Vector2i.ZERO

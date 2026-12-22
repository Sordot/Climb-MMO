class_name QuestConfig
extends Resource
## Data-driven Quest definition resource (Slice 0.13).
## Loaded via QuestRegistry; never hardcode quest rules or rewards inside controllers.

@export var quest_id: String = ""
@export var title: String = ""
@export var level: int = 1
@export var min_level: int = 1
@export var giver_npc_id: String = ""
@export var turn_in_npc_id: String = ""
@export var prerequisite_quest_ids: PackedStringArray = PackedStringArray()

@export_multiline var summary: String = ""
@export_multiline var offer_text: String = ""
@export_multiline var progress_text: String = ""
@export_multiline var completion_text: String = ""

@export var objectives: Array[QuestObjective] = []

## Slice 0.26: One-time starter items granted into bag upon quest accept (e.g., T0 tools / starter reagents).
## Protected by CharacterRecord.granted_quest_starter_ids + Bag/Bank ownership + atomic bag-space validation.
@export var accept_grant_items: PackedStringArray = PackedStringArray()

@export var reward_xp: int = 0
@export var reward_gold: int = 0
## Optional profession XP rewards on completion: Dictionary{ prof_id: String -> xp_amount: int }.
@export var reward_prof_xp: Dictionary = {}
@export var guaranteed_items: Array[QuestRewardEntry] = []
@export var choice_items: Array[QuestRewardEntry] = []

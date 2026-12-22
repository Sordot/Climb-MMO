class_name QuestObjective
extends Resource
## Strictly typed single objective entry inside a QuestConfig (Slice 0.13).

enum ObjectiveType {
	KILL_MOB = 0,
	COLLECT_ITEM = 1,
	CRAFT_ITEM = 2,
	TALK_TO_NPC = 3,
}

@export var objective_type: ObjectiveType = ObjectiveType.KILL_MOB
@export var target_id: String = ""
@export var description: String = ""
@export var required_count: int = 1
@export var consume_on_turn_in: bool = false
## When true (for non-consumed gather+craft tutorial objectives), latches high-water-mark bag progress
## so crafting with gathered materials preserves the [✓] gather checkmark instead of resetting to 0.
@export var sticky_progress: bool = false


func get_display_label() -> String:
	if not description.is_empty():
		return description
	match objective_type:
		ObjectiveType.KILL_MOB:
			return "Slay %s" % target_id.replace("_", " ").capitalize()
		ObjectiveType.COLLECT_ITEM:
			var cfg: ItemConfig = ItemRegistry.get_item(target_id)
			return "Collect %s" % (cfg.display_name if cfg != null else target_id)
		ObjectiveType.CRAFT_ITEM:
			var rcfg: RecipeConfig = RecipeRegistry.get_recipe(target_id)
			return "Craft %s" % (rcfg.display_name if rcfg != null else target_id)
		ObjectiveType.TALK_TO_NPC:
			return "Speak with %s" % target_id.replace("_", " ").capitalize()
	return target_id

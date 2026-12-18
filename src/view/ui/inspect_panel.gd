class_name InspectPanel
extends CanvasLayer
## Read-only server-authoritative Player Inspect panel with live 3x Paper-Doll (Slice 0.8b).
## Reuses CharacterPaperDollWidget so inspected peers display their live equipped rig,
## 6 rarity-bordered read-only icon slots, hover tooltips, and 2-column computed stats.

@onready var _title_label: Label = $Panel/VBox/Header/TitleLabel
@onready var _close_btn: Button = $Panel/VBox/Header/CloseButton
@onready var _paper_doll_host: VBoxContainer = $Panel/VBox/PaperDollHost

var _paper_doll: CharacterPaperDollWidget = null


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		visible = false
		return
	visible = false
	UiThemeFactory.apply_theme(self)
	UiThemeFactory.apply_bold_font(_title_label, 14)

	_paper_doll = CharacterPaperDollWidget.new(true)
	_paper_doll_host.add_child(_paper_doll)

	visibility_changed.connect(func() -> void:
		if _paper_doll != null:
			_paper_doll.set_preview_active(visible)
		if not visible:
			TooltipOverlay.hide_now()
	)
	_close_btn.focus_mode = Control.FOCUS_NONE
	_close_btn.pressed.connect(func() -> void:
		_close_btn.release_focus()
		visible = false
	)


func show_inspect(payload: Dictionary) -> void:
	if _title_label == null or _paper_doll == null:
		return

	var pid: int = int(payload.get("peer_id", 0))
	var cls_name: String = str(payload.get("class_name", "Adventurer"))
	var lv: int = int(payload.get("level", 1))
	var ghost_tag: String = "  [GHOST]" if bool(payload.get("is_ghost", false)) else ""
	_title_label.text = "Inspect: P%d" % pid

	var max_hp: int = int(roundf(float(payload.get("max_hp", 100.0))))
	var uses_mana: bool = bool(payload.get("uses_mana", false))
	var max_mana: int = int(roundf(float(payload.get("max_mana", 0.0))))
	var b_hp: int = int(roundf(float(payload.get("bonus_hp", 0.0))))
	var b_dmg: int = int(roundf(float(payload.get("bonus_damage", 0.0))))
	var b_def: int = int(roundf(float(payload.get("bonus_defense", 0.0))))
	var eq_dict: Dictionary = payload.get("equipped", {}) as Dictionary

	var race_id: String = str(payload.get("race_id", "human")).to_lower()
	if race_id.is_empty():
		race_id = "human"
	var race_name: String = RaceRegistry.get_display_name(race_id)
	var identity_txt: String = "Lv %d %s %s%s" % [lv, race_name, cls_name, ghost_tag]
	var cls_key: String = str(payload.get("class_id", cls_name)).to_lower()
	_paper_doll.update_sheet(identity_txt, eq_dict, max_hp, uses_mana, max_mana, b_dmg, b_def, b_hp, cls_key, race_id)

	visible = true
	_paper_doll.set_preview_active(true)

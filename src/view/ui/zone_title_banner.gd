class_name ZoneTitleBanner
extends CanvasLayer
## Client-only non-blocking Zone Entry Title Card & Boss Slain Victory Banner (Slice 0.10 M2).
## Pixel-framed obsidian-and-gold fade-in/hold/fade-out card, strictly MOUSE_FILTER_IGNORE & --headless safe.

const FADE_IN_SEC: float = 0.35
const HOLD_SEC: float = 2.25
const BOSS_HOLD_SEC: float = 3.2
const FADE_OUT_SEC: float = 0.70

const ZONE_META: Dictionary = {
	"floor_01": {
		"title": "Floor 1 — Sanctuary Hub",
		"subtitle": "Refuge of the Ascenders  ·  Levels 1–3",
		"accent": Color(0.95, 0.76, 0.30, 1.0),
	},
	"floor_02": {
		"title": "Floor 2 — Echoing Caverns",
		"subtitle": "Limestone Roosts & Shale Fissures  ·  Levels 3–4",
		"accent": Color(0.86, 0.72, 0.44, 1.0),
	},
	"floor_03": {
		"title": "Floor 3 — Obsidian Vein",
		"subtitle": "Crystalline Basalt & Violet Seams  ·  Levels 4–6",
		"accent": Color(0.78, 0.40, 0.98, 1.0),
	},
	"floor_04": {
		"title": "Floor 4 — Fungal Wilds",
		"subtitle": "Overgrown Cavern Depths  ·  Levels 5–8",
		"accent": Color(0.38, 0.90, 0.66, 1.0),
	},
	"dungeon_sunken_den": {
		"title": "Sunken Den — Lair of the Matriarch",
		"subtitle": "3-Player Instanced Dungeon  ·  Levels 5+",
		"accent": Color(0.92, 0.36, 0.78, 1.0),
	},
}

var _disabled: bool = false
var _active: bool = false
var _elapsed: float = 0.0
var _hold_duration: float = HOLD_SEC
var _last_floor_shown: String = ""

@onready var _panel: PanelContainer = $TopCenter/BannerPanel
@onready var _top_rule: ColorRect = $TopCenter/BannerPanel/VBox/TopRule
@onready var _title_label: Label = $TopCenter/BannerPanel/VBox/TitleLabel
@onready var _sub_label: Label = $TopCenter/BannerPanel/VBox/SubtitleLabel
@onready var _bottom_rule: ColorRect = $TopCenter/BannerPanel/VBox/BottomRule


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		_disabled = true
		visible = false
		set_process(false)
		return
	visible = false
	UiThemeFactory.apply_theme(self)
	if _title_label != null:
		UiThemeFactory.apply_bold_font(_title_label, 19)
		UiThemeFactory.apply_hud_outline(_title_label, 3)
	if _sub_label != null:
		UiThemeFactory.apply_hud_outline(_sub_label, 2)
	set_process(false)


func reset_zone_history() -> void:
	_last_floor_shown = ""
	_active = false
	visible = false
	set_process(false)


func show_zone_entry(floor_id: String, force: bool = false) -> void:
	if _disabled or floor_id.is_empty():
		return
	if not force and floor_id == _last_floor_shown:
		return
	_last_floor_shown = floor_id
	var meta: Dictionary = ZONE_META.get(floor_id, {}) as Dictionary
	var title_txt: String = str(meta.get("title", floor_id.capitalize()))
	var sub_txt: String = str(meta.get("subtitle", "Uncharted Floor"))
	var accent: Color = meta.get("accent", UiThemeFactory.COL_GOLD) as Color
	_display_banner(title_txt, sub_txt, accent, HOLD_SEC)


func show_boss_slain(boss_name: String = "Stoneback Matriarch") -> void:
	if _disabled:
		return
	_display_banner(
		"%s Slain!" % boss_name,
		"The Obsidian Seal shatters  ·  Victory across the Sunken Den",
		Color(1.0, 0.78, 0.28, 1.0),
		BOSS_HOLD_SEC,
		Color(0.14, 0.05, 0.11, 0.94)
	)


func _display_banner(
	title_txt: String,
	sub_txt: String,
	accent: Color,
	hold_sec: float,
	bg_col: Color = Color(0.045, 0.055, 0.088, 0.90)
) -> void:
	if _panel == null:
		return
	var sb: StyleBoxFlat = UiThemeFactory.make_box(bg_col, Color(accent.r, accent.g, accent.b, 0.92), 2, 5, 24, 10)
	_panel.add_theme_stylebox_override(&"panel", sb)
	if _top_rule != null:
		_top_rule.color = Color(accent.r, accent.g, accent.b, 0.72)
	if _bottom_rule != null:
		_bottom_rule.color = Color(accent.r, accent.g, accent.b, 0.72)
	if _title_label != null:
		_title_label.text = title_txt
		_title_label.add_theme_color_override(&"font_color", accent.lightened(0.22))
	if _sub_label != null:
		_sub_label.text = sub_txt
		_sub_label.add_theme_color_override(&"font_color", Color(0.84, 0.88, 0.95, 0.96))

	_elapsed = 0.0
	_hold_duration = hold_sec
	_active = true
	visible = true
	_panel.modulate = Color(1.0, 1.0, 1.0, 0.0)
	set_process(true)


func _process(delta: float) -> void:
	if not _active or _panel == null:
		set_process(false)
		return
	_elapsed += delta
	var total: float = FADE_IN_SEC + _hold_duration + FADE_OUT_SEC
	if _elapsed >= total:
		_active = false
		visible = false
		set_process(false)
		return
	var alpha: float = 1.0
	if _elapsed < FADE_IN_SEC:
		alpha = clampf(_elapsed / FADE_IN_SEC, 0.0, 1.0)
	elif _elapsed > FADE_IN_SEC + _hold_duration:
		alpha = 1.0 - clampf((_elapsed - FADE_IN_SEC - _hold_duration) / FADE_OUT_SEC, 0.0, 1.0)
	_panel.modulate = Color(1.0, 1.0, 1.0, alpha)

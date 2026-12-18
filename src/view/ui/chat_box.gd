class_name ChatBox
extends CanvasLayer
## Compact bottom-left Local (/s) & Party (/p) chat UI with Chat-Gated Shift-Click [Item Link]s (Slice 0.10 M3).
## Guardrail: Unfocused clicks on empty/non-link log area stay combat-transparent; hovering or clicking
## a rendered [Item Link] opens TooltipOverlay.show_item() cleanly without leaking world clicks.

signal send_message_requested(channel: String, text: String)

const MAX_LOG_LINES: int = 40
const MAX_LINKS_PER_MESSAGE: int = 3

static var _instance: ChatBox = null
static var _token_regex_escaped: RegEx = null
static var _token_regex_raw: RegEx = null

var _active_channel: String = "local"
var _lines: Array[String] = []
var _hovered_link_item_id: String = ""
var _pinned_link_item_id: String = ""

@onready var _log_panel: PanelContainer = $Anchor/VBox/LogPanel
@onready var _log_text: RichTextLabel = $Anchor/VBox/LogPanel/LogText
@onready var _channel_btn: Button = $Anchor/VBox/InputRow/ChannelButton
@onready var _chat_input: LineEdit = $Anchor/VBox/InputRow/ChatInput


static func _ensure_regex() -> void:
	if _token_regex_escaped == null:
		_token_regex_escaped = RegEx.new()
		_token_regex_escaped.compile("\\[lb\\]\\[lb\\]item:([a-z0-9_]+)\\]\\]")
	if _token_regex_raw == null:
		_token_regex_raw = RegEx.new()
		_token_regex_raw.compile("\\[\\[item:([a-z0-9_]+)\\]\\]")


## Guardrail: Strict Open-Chat Gate for Shift+Left-Click item linking from ItemSlotWidget.
static func is_input_active() -> bool:
	if not is_instance_valid(_instance) or not _instance.visible or _instance._chat_input == null:
		return false
	return _instance._chat_input.has_focus()


## Returns true ONLY when the pointer is directly over a clickable [Item Link] (keeps rest of log click-through!).
static func is_hovering_item_link() -> bool:
	if not is_instance_valid(_instance) or not _instance.visible:
		return false
	return not _instance._hovered_link_item_id.is_empty()


## Inserts a [[item:<id>]] token at caret while keeping focus cleanly inside ChatInput (max 3 links/msg).
static func insert_item_link(cfg: ItemConfig) -> bool:
	if cfg == null or not is_input_active():
		return false
	var inp: LineEdit = _instance._chat_input
	_ensure_regex()
	var existing: Array[RegExMatch] = _token_regex_raw.search_all(inp.text)
	if existing.size() >= MAX_LINKS_PER_MESSAGE:
		inp.grab_focus()
		return false
	var token: String = "[[item:%s]]" % cfg.item_id
	var cur_txt: String = inp.text
	var caret: int = clampi(inp.caret_column, 0, cur_txt.length())
	var prefix_sp: String = " " if (caret > 0 and not cur_txt.substr(caret - 1, 1).strip_edges().is_empty()) else ""
	var suffix_sp: String = " "
	var insert_str: String = prefix_sp + token + suffix_sp
	if cur_txt.length() + insert_str.length() > inp.max_length:
		inp.grab_focus()
		return false
	inp.text = cur_txt.substr(0, caret) + insert_str + cur_txt.substr(caret)
	inp.grab_focus()
	inp.caret_column = caret + insert_str.length()
	return true


## Converts [[item:<id>]] tokens into readable [Item Name] for overhead speech bubbles.
static func prettify_item_tokens(raw_text: String) -> String:
	if not raw_text.contains("[[item:"):
		return raw_text
	_ensure_regex()
	var matches: Array[RegExMatch] = _token_regex_raw.search_all(raw_text)
	if matches.is_empty():
		return raw_text
	var out: String = ""
	var cursor: int = 0
	for m: RegExMatch in matches:
		out += raw_text.substr(cursor, m.get_start() - cursor)
		var iid: String = m.get_string(1)
		var cfg: ItemConfig = ItemRegistry.get_item(iid)
		if cfg != null:
			out += "[%s]" % cfg.display_name
		else:
			out += m.get_string(0)
		cursor = m.get_end()
	out += raw_text.substr(cursor)
	return out


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		visible = false
		return
	_instance = self
	visible = false
	UiThemeFactory.apply_theme(self)
	if _log_panel != null:
		_log_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_log_panel.add_theme_stylebox_override(
			&"panel",
			UiThemeFactory.make_box(Color(0.035, 0.045, 0.072, 0.62), Color(0.26, 0.32, 0.44, 0.50), 1, 4, 7, 5)
		)
	if _log_text != null:
		# PASS allows meta_hover/meta_clicked on [url=item:...] links while ClientWorldController
		# only blocks world LMB/RMB when ChatBox.is_hovering_item_link() is true!
		_log_text.mouse_filter = Control.MOUSE_FILTER_PASS
		_log_text.focus_mode = Control.FOCUS_NONE
		_log_text.meta_underlined = false
		_log_text.add_theme_color_override(&"font_outline_color", Color(0.01, 0.02, 0.03, 0.96))
		_log_text.add_theme_constant_override(&"outline_size", 2)
		_log_text.meta_hover_started.connect(_on_meta_hover_started)
		_log_text.meta_hover_ended.connect(_on_meta_hover_ended)
		_log_text.meta_clicked.connect(_on_meta_clicked)
	_channel_btn.focus_mode = Control.FOCUS_NONE
	_channel_btn.pressed.connect(_on_toggle_channel)
	_chat_input.text_submitted.connect(_on_text_submitted)
	_refresh_channel_button()


func _exit_tree() -> void:
	if _instance == self:
		_instance = null


func _input(event: InputEvent) -> void:
	if _pinned_link_item_id.is_empty():
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and _hovered_link_item_id.is_empty():
			_pinned_link_item_id = ""
			TooltipOverlay.hide_now()
	elif event.is_action_pressed(&"ui_cancel"):
		_pinned_link_item_id = ""
		TooltipOverlay.hide_now()


func focus_chat() -> void:
	if not visible or _chat_input == null:
		return
	_chat_input.grab_focus()
	_chat_input.caret_column = _chat_input.text.length()


func unfocus_chat() -> void:
	if _chat_input != null and _chat_input.has_focus():
		_chat_input.release_focus()


func is_chat_focused() -> bool:
	return _chat_input != null and _chat_input.has_focus()


func append_message(channel: String, sender_peer_id: int, text: String) -> void:
	# Guardrail: Escape ALL raw user BBCode first, then expand ONLY valid ItemRegistry [[item:<id>]] tokens.
	var formatted: String = _format_item_links(text.replace("[", "[lb]"))
	var line: String = ""
	if channel == "party":
		line = "[color=#66d8ff][Party] P%d: %s[/color]" % [sender_peer_id, formatted]
	elif channel == "error":
		line = "[color=#ff7272][Notice] %s[/color]" % formatted
	elif channel == "system":
		line = "[color=#e8d068][System] %s[/color]" % formatted
	else:
		line = "[color=#f2f4fa][Local] P%d: %s[/color]" % [sender_peer_id, formatted]

	_lines.append(line)
	while _lines.size() > MAX_LOG_LINES:
		_lines.remove_at(0)
	if _log_text != null:
		_log_text.text = "\n".join(_lines)
		_log_text.scroll_to_line(maxi(0, _log_text.get_line_count() - 1))


func _format_item_links(escaped_text: String) -> String:
	if not escaped_text.contains("[lb][lb]item:"):
		return escaped_text
	_ensure_regex()
	var matches: Array[RegExMatch] = _token_regex_escaped.search_all(escaped_text)
	if matches.is_empty():
		return escaped_text
	var out: String = ""
	var cursor: int = 0
	var count: int = 0
	for m: RegExMatch in matches:
		out += escaped_text.substr(cursor, m.get_start() - cursor)
		var iid: String = m.get_string(1)
		var cfg: ItemConfig = ItemRegistry.get_item(iid) if count < MAX_LINKS_PER_MESSAGE else null
		if cfg != null:
			count += 1
			var hex_col: String = "#" + ItemConfig.get_rarity_color(cfg.rarity).to_html(false)
			var safe_name: String = cfg.display_name.replace("[", "[lb]")
			out += "[url=item:%s][color=%s][b][lb]%s][/b][/color][/url]" % [iid, hex_col, safe_name]
		else:
			out += m.get_string(0)
		cursor = m.get_end()
	out += escaped_text.substr(cursor)
	return out


func _on_meta_hover_started(meta: Variant) -> void:
	var s: String = str(meta)
	if not s.begins_with("item:"):
		return
	var iid: String = s.substr(5)
	var cfg: ItemConfig = ItemRegistry.get_item(iid)
	if cfg == null:
		return
	_hovered_link_item_id = iid
	TooltipOverlay.show_item(cfg, null, "Chat Item Link")


func _on_meta_hover_ended(_meta: Variant) -> void:
	_hovered_link_item_id = ""
	if _pinned_link_item_id.is_empty():
		TooltipOverlay.hide_now()


func _on_meta_clicked(meta: Variant) -> void:
	var s: String = str(meta)
	if not s.begins_with("item:"):
		return
	var iid: String = s.substr(5)
	var cfg: ItemConfig = ItemRegistry.get_item(iid)
	if cfg == null:
		return
	if _pinned_link_item_id == iid:
		_pinned_link_item_id = ""
		TooltipOverlay.hide_now()
	else:
		_pinned_link_item_id = iid
		TooltipOverlay.show_item(cfg, null, "Chat Item Link (Click anywhere to close)")


func _on_toggle_channel() -> void:
	_channel_btn.release_focus()
	_active_channel = "party" if _active_channel == "local" else "local"
	_refresh_channel_button()


func _refresh_channel_button() -> void:
	if _channel_btn == null:
		return
	if _active_channel == "party":
		_channel_btn.text = "[Party]"
		_channel_btn.modulate = Color(0.45, 0.88, 1.0, 1.0)
	else:
		_channel_btn.text = "[Local]"
		_channel_btn.modulate = Color(0.95, 0.96, 1.0, 1.0)


func _on_text_submitted(raw: String) -> void:
	var trimmed: String = raw.strip_edges()
	_chat_input.text = ""
	_chat_input.release_focus()
	if trimmed.is_empty():
		return

	var chan: String = _active_channel
	var msg: String = trimmed
	if trimmed.begins_with("/p "):
		chan = "party"
		msg = trimmed.substr(3).strip_edges()
		_active_channel = "party"
		_refresh_channel_button()
	elif trimmed.begins_with("/s "):
		chan = "local"
		msg = trimmed.substr(3).strip_edges()
		_active_channel = "local"
		_refresh_channel_button()

	if not msg.is_empty():
		send_message_requested.emit(chan, msg)

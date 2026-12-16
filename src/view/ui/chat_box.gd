class_name ChatBox
extends CanvasLayer
## Compact bottom-left Local (/s) & Party (/p) chat UI (Slice 0.6c).
## Click-through guardrail: message log uses mouse_filter = IGNORE so bottom-left never blocks LMB/RMB combat.

signal send_message_requested(channel: String, text: String)

const MAX_LOG_LINES: int = 40

var _active_channel: String = "local"
var _lines: Array[String] = []

@onready var _log_panel: PanelContainer = $Anchor/VBox/LogPanel
@onready var _log_text: RichTextLabel = $Anchor/VBox/LogPanel/LogText
@onready var _channel_btn: Button = $Anchor/VBox/InputRow/ChannelButton
@onready var _input: LineEdit = $Anchor/VBox/InputRow/ChatInput


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		visible = false
		return
	visible = false
	UiThemeFactory.apply_theme(self)
	if _log_panel != null:
		_log_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_log_panel.add_theme_stylebox_override(
			&"panel",
			UiThemeFactory.make_box(Color(0.035, 0.045, 0.072, 0.56), Color(0.24, 0.30, 0.42, 0.45), 1, 4, 7, 5)
		)
	if _log_text != null:
		_log_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_log_text.add_theme_color_override(&"font_outline_color", Color(0.01, 0.02, 0.03, 0.96))
		_log_text.add_theme_constant_override(&"outline_size", 2)
	_channel_btn.focus_mode = Control.FOCUS_NONE
	_channel_btn.pressed.connect(_on_toggle_channel)
	_input.text_submitted.connect(_on_text_submitted)
	_refresh_channel_button()


func focus_chat() -> void:
	if not visible or _input == null:
		return
	_input.grab_focus()
	_input.caret_column = _input.text.length()


func unfocus_chat() -> void:
	if _input != null and _input.has_focus():
		_input.release_focus()


func is_chat_focused() -> bool:
	return _input != null and _input.has_focus()


func append_message(channel: String, sender_peer_id: int, text: String) -> void:
	var escaped: String = text.replace("[", "[lb]")
	var line: String = ""
	if channel == "party":
		line = "[color=#66d8ff][Party] P%d: %s[/color]" % [sender_peer_id, escaped]
	elif channel == "system":
		line = "[color=#e8d068][System] %s[/color]" % escaped
	else:
		line = "[color=#f2f4fa][Local] P%d: %s[/color]" % [sender_peer_id, escaped]

	_lines.append(line)
	while _lines.size() > MAX_LOG_LINES:
		_lines.remove_at(0)
	if _log_text != null:
		_log_text.text = "\n".join(_lines)
		_log_text.scroll_to_line(maxi(0, _log_text.get_line_count() - 1))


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
	_input.text = ""
	_input.release_focus()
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

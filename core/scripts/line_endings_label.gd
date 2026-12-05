class_name LineEndings
extends MenuButton
## Shows line endings settings to user and provides settings changing.

func _ready() -> void:
	Documents.watch(&"type_timer_timeout", _update_label)
	Signals.settings_changed.connect(_update_label)
	Signals.active_document_changed.connect(_on_document_changed)
	get_popup().id_pressed.connect(_on_id_pressed)
	_update_label()


## [code]active_document_changed[/code] carries the new document, this label only needs the text.
func _on_document_changed(_doc: EditorDocument) -> void:
	_update_label()


func _update_label() -> void:
	# This node can become ready before the line-ending action script defines its presets.
	var _is_enable: bool = Settings.get_setting("edit", "normalize_line_endings", true)
	var _char: String = str(Settings.get_setting("edit", "line_endings", "LF"))
	if not _char in S.LINE_ENDINGS:
		# An old build could store a value that is not a real line ending, it shows the default.
		_char = S.LINE_ENDINGS[0]
	if _is_enable:
		text = _char
	else:
		var _text := Global.get_editor_text()
		_text = _text.replace("<<CRLF>>", "")
		_text = _text.replace("\r\n", "<<CRLF>>")
		var _crlf_count := _text.count("<<CRLF>>")
		var _lf_count := _text.count("\n")
		var _cr_count := _text.count("\r")
		if _lf_count >= _crlf_count and _lf_count >= _cr_count:
			text = "LF"
		elif _crlf_count >= _cr_count and _crlf_count >= _lf_count:
			text = "CRLF"
		else:
			text = "CR"
	if not _is_enable:
		text += "*"
	tooltip_text = "Current EOL" + (
		"\n*Auto normalizer is disabled"
		if not _is_enable else
		""
	)


func _on_id_pressed(id: int) -> void:
	match id:
		0:
			_eol_to("\n")
		1:
			_eol_to("\r\n")
		2:
			_eol_to("\r")


func _eol_to(to: String) -> void:
	var _text := Global.get_editor_text()
	_text = _text.replace("\r\n", "\n")
	_text = _text.replace("\r", "\n")
	_text = _text.replace("\n", to)
	Global.set_editor_text(_text, true)
	var _save_eol: String
	if to == "\n":
		_save_eol = "LF"
	elif to == "\r\n":
		_save_eol = "CRLF"
	else:
		_save_eol = "CR"
	Settings.set_setting("edit", "line_endings", _save_eol)

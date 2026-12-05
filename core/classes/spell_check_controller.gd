class_name SpellCheckController
extends Node
## Connects an [Editor] to an offline [SpellCheckProvider] and its context-menu actions.

## Maximum lines processed in one frame while scanning a document.
const SCAN_BATCH_SIZE := 120
## Context-menu identifier for the spelling submenu.
const MENU_ROOT_ID := TextEdit.MENU_MAX + 100
## First identifier reserved for replacement suggestions.
const MENU_SUGGESTION_ID := MENU_ROOT_ID + 100
## Context-menu identifier for ignoring a word.
const MENU_IGNORE_ID := MENU_ROOT_ID + 200
## Context-menu identifier for adding a word to the custom dictionary.
const MENU_ADD_TO_DICTIONARY_ID := MENU_IGNORE_ID + 1
## Color used for misspelling markers.
const MARKER_COLOR := Color("e85d75")

## Provider shared by every document so the bundled dictionary is stored only once.
static var _shared_provider := WordListSpellProvider.new()
## Whether [member _shared_provider] loaded the bundled dictionary.
static var _dictionary_loaded := false

## Editor owned by this controller.
var _editor: Editor
## Offline provider for the current language.
var _provider: WordListSpellProvider = _shared_provider
## Tokenizer and per-line result cache.
var _session := SpellCheckSession.new(_provider)
## Native submenu used for keyboard-accessible spelling actions.
var _spell_menu := PopupMenu.new()
## Lines changed since the last typing debounce.
var _queued_lines: Dictionary = {}
## Suggestions currently displayed in [member _spell_menu].
var _menu_suggestions: Array[String] = []
## Issue currently displayed in [member _spell_menu].
var _menu_issue: Dictionary = {}
## Configured file extensions.
var _file_extensions: Array[String] = []
## First line of a pending whole-document scan, or [code]-1[/code].
var _full_scan_start := -1
## Incremented whenever pending work becomes stale.
var _generation := 0
## Line count observed before the most recent edit.
var _last_line_count := 0
## Whether the configured provider is ready.
var _provider_ready := false
## Whether spell checking is enabled in settings.
var _enabled := false


## Connects the controller to [param editor].
func setup(editor: Editor) -> void:
	_editor = editor
	_last_line_count = _editor.get_line_count()
	_setup_menu()
	_editor.lines_edited_from.connect(_on_lines_edited_from)
	_editor.text_set.connect(_on_text_set)
	_editor.type_timer_timeout.connect(_on_type_timer_timeout)
	Signals.settings_changed.connect(_reload_settings)
	Signals.active_document_changed.connect(_on_active_document_changed)
	_reload_settings()


## Draws a subtle underline for every visible misspelling.
func draw_markers() -> void:
	if not _can_check_document():
		return
	var first_visible := _editor.get_first_visible_line()
	var last_visible := _editor.get_last_full_visible_line() + 1
	for issue: Dictionary in _session.get_issues_in_range(first_visible, last_visible):
		_draw_marker(issue)


func _setup_menu() -> void:
	var root_menu := _editor.get_menu()
	root_menu.add_submenu_node_item(tr("Spelling"), _spell_menu, MENU_ROOT_ID)
	root_menu.about_to_popup.connect(_prepare_menu)
	_spell_menu.id_pressed.connect(_on_spell_menu_pressed)


func _reload_settings() -> void:
	_enabled = Settings.get_setting("spell_check", "enabled", true)
	_file_extensions.clear()
	for value in Settings.get_setting("spell_check", "file_extensions", ["txt", "md", "markdown"]):
		var extension := str(value).strip_edges().trim_prefix(".").to_lower()
		if not extension.is_empty() and not _file_extensions.has(extension):
			_file_extensions.append(extension)
	if not _dictionary_loaded:
		_dictionary_loaded = _provider.register_word_list("en", S.ENGLISH_DICTIONARY) == OK
	var language := str(Settings.get_setting("spell_check", "language", "en"))
	_provider_ready = _dictionary_loaded and _provider.set_language(language) == OK
	_provider.set_custom_words(Settings.get_setting("spell_check", "custom_words", []))
	_session.set_ignored_words(Settings.get_setting("spell_check", "ignored_words", []))
	_request_full_scan(0)


func _on_active_document_changed(_document: EditorDocument) -> void:
	if _is_active_editor():
		_request_full_scan(0)
	else:
		_generation += 1
		_editor.queue_redraw()


func _on_lines_edited_from(from_line: int, to_line: int) -> void:
	_generation += 1
	var first := maxi(0, mini(from_line, to_line))
	var last := maxi(from_line, to_line)
	var line_count_changed := _last_line_count != _editor.get_line_count()
	_last_line_count = _editor.get_line_count()
	var fence_changed := false
	for line in range(first, mini(last + 1, _editor.get_line_count())):
		fence_changed = (
			fence_changed
			or _session.line_was_fence(line)
			or SpellCheckSession.is_fence_marker(_editor.get_line(line))
		)
	if line_count_changed or fence_changed:
		_session.invalidate_from(first)
		_full_scan_start = first if _full_scan_start == -1 else mini(_full_scan_start, first)
		_queued_lines.clear()
		return
	for line in range(first, mini(last + 1, _editor.get_line_count())):
		_queued_lines[line] = true


func _on_text_set() -> void:
	_last_line_count = _editor.get_line_count()
	_request_full_scan(0)


func _on_type_timer_timeout() -> void:
	if not _can_check_document():
		_clear_results()
		return
	if _full_scan_start != -1:
		_start_full_scan()
		return
	var lines: Array = _queued_lines.keys()
	_queued_lines.clear()
	lines.sort()
	var all_lines := _editor.text.split("\n", true)
	for line: int in lines:
		if line >= _editor.get_line_count():
			continue
		_session.check_line(
			_editor.get_line(line),
			line,
			_is_markdown(),
			SpellCheckSession.is_fenced_before(all_lines, line) if _is_markdown() else false
		)
	_session.trim_after(_editor.get_line_count() - 1)
	_editor.queue_redraw()


func _request_full_scan(start_line: int) -> void:
	_generation += 1
	_session.invalidate_from(start_line)
	_full_scan_start = start_line if _full_scan_start == -1 else mini(_full_scan_start, start_line)
	_queued_lines.clear()
	if _editor and _editor.is_inside_tree():
		_start_full_scan.call_deferred()


func _start_full_scan() -> void:
	if not _can_check_document():
		_clear_results()
		return
	if _full_scan_start == -1:
		return
	var start := clampi(_full_scan_start, 0, maxi(0, _editor.get_line_count() - 1))
	_full_scan_start = -1
	var generation := _generation
	var all_lines := _editor.text.split("\n", true)
	var fenced := SpellCheckSession.is_fenced_before(all_lines, start) if _is_markdown() else false
	_process_scan_batch(generation, start, fenced)


func _process_scan_batch(generation: int, start_line: int, fenced: bool) -> void:
	if generation != _generation or not _can_check_document():
		return
	var line_count := _editor.get_line_count()
	var end_line := mini(start_line + SCAN_BATCH_SIZE, line_count)
	var markdown := _is_markdown()
	for line in range(start_line, end_line):
		var text := _editor.get_line(line)
		_session.check_line(text, line, markdown, fenced)
		if markdown and SpellCheckSession.is_fence_marker(text):
			fenced = not fenced
	_editor.queue_redraw()
	if end_line < line_count:
		_process_scan_batch.call_deferred(generation, end_line, fenced)
	else:
		_session.trim_after(line_count - 1)


func _prepare_menu() -> void:
	var root_menu := _editor.get_menu()
	_menu_issue = {}
	_menu_suggestions.clear()
	_spell_menu.clear()
	if _can_check_document():
		_menu_issue = _session.issue_at(_editor.get_caret_line(), _editor.get_caret_column())
	var root_index := root_menu.get_item_index(MENU_ROOT_ID)
	if root_index != -1:
		root_menu.set_item_disabled(root_index, _menu_issue.is_empty())
	if _menu_issue.is_empty():
		return
	for suggestion: String in _menu_issue.get("suggestions", []):
		_menu_suggestions.append(suggestion)
		_spell_menu.add_item(suggestion, MENU_SUGGESTION_ID + _menu_suggestions.size() - 1)
	if _menu_suggestions.is_empty():
		_spell_menu.add_item(tr("No suggestions"))
		_spell_menu.set_item_disabled(0, true)
	_spell_menu.add_separator()
	_spell_menu.add_item(tr("Ignore “{0}”").format([_menu_issue["word"]]), MENU_IGNORE_ID)
	_spell_menu.add_item(
		tr("Add “{0}” to dictionary").format([_menu_issue["word"]]),
		MENU_ADD_TO_DICTIONARY_ID
	)


func _on_spell_menu_pressed(id: int) -> void:
	if _menu_issue.is_empty():
		return
	if id >= MENU_SUGGESTION_ID and id < MENU_SUGGESTION_ID + _menu_suggestions.size():
		_replace_issue(_menu_suggestions[id - MENU_SUGGESTION_ID])
	elif id == MENU_IGNORE_ID:
		_append_setting_word("ignored_words", _menu_issue["word"])
	elif id == MENU_ADD_TO_DICTIONARY_ID:
		_append_setting_word("custom_words", _menu_issue["word"])


func _replace_issue(suggestion: String) -> void:
	_editor.select(
		_menu_issue["line"],
		_menu_issue["start_column"],
		_menu_issue["line"],
		_menu_issue["end_column"]
	)
	_editor.insert_text_at_caret(suggestion)
	_editor.grab_focus()


func _append_setting_word(key: String, word: String) -> void:
	var words: Array = Settings.get_setting("spell_check", key, []).duplicate()
	var normalized := word.to_lower().replace("’", "'")
	for value in words:
		if str(value).to_lower().replace("’", "'") == normalized:
			return
	words.append(normalized)
	words.sort()
	Settings.set_setting("spell_check", key, words)


func _can_check_document() -> bool:
	return _editor and _enabled and _provider_ready and _is_active_editor() and _supports_active_file()


func _is_active_editor() -> bool:
	return Documents.active and Documents.active.editor == _editor


func _supports_active_file() -> bool:
	var extension := Documents.active.path.get_extension().to_lower()
	return extension.is_empty() or _file_extensions.has(extension)


func _is_markdown() -> bool:
	return Documents.active.path.get_extension().to_lower() in ["md", "markdown"]


func _clear_results() -> void:
	_generation += 1
	_full_scan_start = -1
	_queued_lines.clear()
	_session.clear()
	if _editor:
		_editor.queue_redraw()


func _draw_marker(issue: Dictionary) -> void:
	var line: int = issue["line"]
	var start_column: int = issue["start_column"]
	var end_column: int = issue["end_column"]
	if end_column <= start_column:
		return
	var start_rect := _editor.get_rect_at_line_column(line, start_column)
	var end_rect := _editor.get_rect_at_line_column(line, end_column - 1)
	if start_rect.position.x == -1 or start_rect.position.y == -1:
		return
	if end_rect.position.x == -1 or end_rect.position.y == -1:
		return
	var start_x := float(start_rect.position.x)
	var end_x := float(end_rect.end.x)
	var y := float(start_rect.end.y - 1)
	_editor.draw_dashed_line(Vector2(start_x, y), Vector2(end_x, y), MARKER_COLOR, 1.5, 2.0)

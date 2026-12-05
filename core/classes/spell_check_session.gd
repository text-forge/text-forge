class_name SpellCheckSession
extends RefCounted
## Tokenizes and caches spelling results independently from the editor UI.

## Matches Unicode words and permits apostrophes inside them.
var _word_pattern := RegEx.new()
## Provider used for dictionary lookup and suggestions.
var _provider: SpellCheckProvider
## Normalized words ignored for this user.
var _ignored_words: Dictionary = {}
## Cached line results, keyed by line number.
var _line_cache: Dictionary = {}


func _init(provider: SpellCheckProvider = null) -> void:
	_provider = provider
	_word_pattern.compile("[\\p{L}]+(?:['’][\\p{L}]+)*")


## Replaces the active provider and clears cached results.
func set_provider(provider: SpellCheckProvider) -> void:
	_provider = provider
	clear()


## Replaces ignored words and clears cached results.
func set_ignored_words(words: Array) -> void:
	_ignored_words.clear()
	for item in words:
		var word := _normalize_word(str(item))
		if not word.is_empty():
			_ignored_words[word] = true
	clear()


## Checks one line. Unchanged lines return their cached result without querying the provider again.
func check_line(text: String, line: int, markdown := false, fenced_code := false) -> Array[Dictionary]:
	var cached: Dictionary = _line_cache.get(line, {})
	if (
		cached.get("text", "") == text
		and cached.get("markdown", false) == markdown
		and cached.get("fenced_code", false) == fenced_code
	):
		return _duplicate_issues(cached.get("issues", []))

	var issues: Array[Dictionary] = []
	if _provider and not fenced_code and not (markdown and is_fence_marker(text)):
		for result in _word_pattern.search_all(text):
			var word := result.get_string()
			var start := result.get_start()
			var end := result.get_end()
			if _should_skip_word(text, word, start, end, markdown):
				continue
			var normalized := _normalize_word(word)
			if _ignored_words.has(normalized) or _provider.is_word_known(normalized):
				continue
			issues.append(
				{
					"line": line,
					"start_column": start,
					"end_column": end,
					"word": word,
					"suggestions": _provider.suggest(word),
				}
			)
	_line_cache[line] = {
		"text": text,
		"markdown": markdown,
		"fenced_code": fenced_code,
		"issues": issues,
	}
	return _duplicate_issues(issues)


## Removes cached results at and after [param line], for line insertion and deletion.
func invalidate_from(line: int) -> void:
	for cached_line: int in _line_cache.keys():
		if cached_line >= line:
			_line_cache.erase(cached_line)


## Removes cached lines which are no longer present in the document.
func trim_after(last_line: int) -> void:
	for cached_line: int in _line_cache.keys():
		if cached_line > last_line:
			_line_cache.erase(cached_line)


## Clears one line without removing other cached results.
func clear_line(line: int, text := "", markdown := false, fenced_code := false) -> void:
	_line_cache[line] = {
		"text": text,
		"markdown": markdown,
		"fenced_code": fenced_code,
		"issues": [],
	}


## Clears all cached results.
func clear() -> void:
	_line_cache.clear()


## Returns all current issues ordered by line and column.
func get_issues() -> Array[Dictionary]:
	var issues: Array[Dictionary] = []
	var lines: Array = _line_cache.keys()
	lines.sort()
	for line in lines:
		issues.append_array(_duplicate_issues(_line_cache[line].get("issues", [])))
	return issues


## Returns issues in the inclusive line range without walking the rest of the document.
func get_issues_in_range(first_line: int, last_line: int) -> Array[Dictionary]:
	var issues: Array[Dictionary] = []
	for line in range(maxi(0, first_line), last_line + 1):
		issues.append_array(_duplicate_issues(_line_cache.get(line, {}).get("issues", [])))
	return issues


## Returns the issue under [param column] on [param line], or an empty dictionary.
func issue_at(line: int, column: int) -> Dictionary:
	for issue: Dictionary in _line_cache.get(line, {}).get("issues", []):
		if column >= issue["start_column"] and column <= issue["end_column"]:
			return issue.duplicate(true)
	return {}


## Returns whether the cached form of [param line] was a Markdown fence marker.
func line_was_fence(line: int) -> bool:
	return is_fence_marker(_line_cache.get(line, {}).get("text", ""))


## Returns whether [param text] opens or closes a Markdown fenced code block.
static func is_fence_marker(text: String) -> bool:
	var stripped := text.strip_edges(true, false)
	return stripped.begins_with("```") or stripped.begins_with("~~~")


## Returns whether [param line] starts inside a Markdown fenced code block.
static func is_fenced_before(lines: PackedStringArray, line: int) -> bool:
	var fenced := false
	for index in mini(line, lines.size()):
		if is_fence_marker(lines[index]):
			fenced = not fenced
	return fenced


func _should_skip_word(text: String, word: String, start: int, end: int, markdown: bool) -> bool:
	if word.length() <= 1 or (word.length() > 1 and word == word.to_upper()):
		return true
	if _is_inside_url_or_email(text, start, end):
		return true
	if not markdown:
		return false
	return _is_inside_inline_code(text, start) or _is_inside_link_destination(text, start, end)


func _is_inside_inline_code(text: String, column: int) -> bool:
	var opening_end := -1
	var delimiter_length := 0
	var index := 0
	while index < text.length():
		if text[index] != "`":
			index += 1
			continue
		var run_start := index
		while index < text.length() and text[index] == "`":
			index += 1
		var run_length := index - run_start
		if delimiter_length == 0:
			delimiter_length = run_length
			opening_end = index
		elif run_length == delimiter_length:
			if column >= opening_end and column < run_start:
				return true
			delimiter_length = 0
			opening_end = -1
	return delimiter_length > 0 and column >= opening_end


func _is_inside_url_or_email(text: String, start: int, end: int) -> bool:
	var token_start := start
	while token_start > 0 and not text[token_start - 1] in [" ", "\t", "(", "<"]:
		token_start -= 1
	var token_end := end
	while token_end < text.length() and not text[token_end] in [" ", "\t", ")", ">"]:
		token_end += 1
	var token := text.substr(token_start, token_end - token_start).to_lower()
	return (
		token.begins_with("http://")
		or token.begins_with("https://")
		or token.begins_with("www.")
		or token.begins_with("mailto:")
		or (token.contains("@") and token.contains("."))
	)


func _is_inside_link_destination(text: String, start: int, end: int) -> bool:
	var open_parenthesis := text.rfind("(", start)
	var close_parenthesis := text.find(")", end)
	return open_parenthesis > 0 and text[open_parenthesis - 1] == "]" and close_parenthesis != -1


func _normalize_word(word: String) -> String:
	return word.to_lower().replace("’", "'")


func _duplicate_issues(issues: Array) -> Array[Dictionary]:
	var duplicated: Array[Dictionary] = []
	for issue: Dictionary in issues:
		duplicated.append(issue.duplicate(true))
	return duplicated

class_name WordListSpellProvider
extends SpellCheckProvider
## Offline spell-check provider backed by newline-separated word lists.

## Registered dictionaries, keyed by normalized language code.
var _languages: Dictionary = {}
## Words added through [method set_custom_words].
var _custom_words: Dictionary = {}
## Combined active dictionary.
var _active_words: Dictionary = {}
## Active words grouped by length to keep suggestion lookup bounded.
var _active_buckets: Dictionary = {}
## Currently selected language.
var _language := ""


## Loads and registers a newline-separated dictionary at [param path].
func register_word_list(language: String, path: String) -> Error:
	var file := FileAccess.open(path, FileAccess.READ)
	if not file:
		return FileAccess.get_open_error()
	var words: Array[String] = []
	while not file.eof_reached():
		var word := file.get_line().strip_edges()
		if not word.is_empty():
			words.append(word)
	file.close()
	register_words(language, words)
	return OK


## Registers [param words] for [param language]. Existing words for that language are replaced.
func register_words(language: String, words: Array) -> void:
	var normalized_language := _normalize_language(language)
	var dictionary: Dictionary = {}
	for item in words:
		var word := _normalize_word(str(item))
		if not word.is_empty():
			dictionary[word] = true
	_languages[normalized_language] = dictionary
	if _language.is_empty() or _language == normalized_language:
		_language = normalized_language
		_rebuild_active_dictionary()


func supports_language(language: String) -> bool:
	return _languages.has(_normalize_language(language))


func set_language(language: String) -> Error:
	var normalized_language := _normalize_language(language)
	if not _languages.has(normalized_language):
		return ERR_DOES_NOT_EXIST
	_language = normalized_language
	_rebuild_active_dictionary()
	return OK


func set_custom_words(words: Array) -> void:
	_custom_words.clear()
	for item in words:
		var word := _normalize_word(str(item))
		if not word.is_empty():
			_custom_words[word] = true
	_rebuild_active_dictionary()


func is_word_known(word: String) -> bool:
	return _active_words.has(_normalize_word(word))


func suggest(word: String, limit := 5) -> Array[String]:
	var normalized := _normalize_word(word)
	var suggestions: Array[String] = []
	if normalized.is_empty() or limit <= 0:
		return suggestions

	var max_distance := 1 if normalized.length() <= 4 else (2 if normalized.length() <= 8 else 3)
	var ranked: Array[Dictionary] = []
	for length in range(
		maxi(1, normalized.length() - max_distance),
		normalized.length() + max_distance + 1
	):
		for candidate: String in _active_buckets.get(length, []):
			var distance := _edit_distance(normalized, candidate)
			if distance <= max_distance:
				ranked.append({"word": candidate, "distance": distance})
	ranked.sort_custom(
		func(first: Dictionary, second: Dictionary) -> bool:
			if first["distance"] == second["distance"]:
				return first["word"] < second["word"]
			return first["distance"] < second["distance"]
	)
	for item in ranked:
		if suggestions.size() == limit:
			break
		suggestions.append(_match_case(item["word"], word))
	return suggestions


func _rebuild_active_dictionary() -> void:
	_active_words.clear()
	_active_buckets.clear()
	if _languages.has(_language):
		_active_words.merge(_languages[_language], true)
	_active_words.merge(_custom_words, true)
	for word: String in _active_words:
		var length := word.length()
		if not _active_buckets.has(length):
			_active_buckets[length] = []
		_active_buckets[length].append(word)


func _normalize_language(language: String) -> String:
	return language.strip_edges().to_lower().replace("_", "-")


func _normalize_word(word: String) -> String:
	return word.strip_edges().to_lower().replace("’", "'")


func _match_case(suggestion: String, source: String) -> String:
	if source == source.to_upper() and source.length() > 1:
		return suggestion.to_upper()
	if not source.is_empty() and source[0] == source[0].to_upper():
		return suggestion.capitalize()
	return suggestion


## Returns the optimal-string-alignment distance, including adjacent transpositions such as
## [code]teh[/code] to [code]the[/code].
func _edit_distance(first: String, second: String) -> int:
	var previous_previous: Array[int] = []
	var previous: Array[int] = []
	for column in second.length() + 1:
		previous.append(column)
	for row in range(1, first.length() + 1):
		var current: Array[int] = [row]
		for column in range(1, second.length() + 1):
			var substitution_cost := 0 if first[row - 1] == second[column - 1] else 1
			var distance := mini(
				mini(current[column - 1] + 1, previous[column] + 1),
				previous[column - 1] + substitution_cost
			)
			if (
				row > 1
				and column > 1
				and first[row - 1] == second[column - 2]
				and first[row - 2] == second[column - 1]
			):
				distance = mini(distance, previous_previous[column - 2] + 1)
			current.append(distance)
		previous_previous = previous
		previous = current
	return previous[second.length()]

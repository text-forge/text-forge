class_name SpellCheckProvider
extends RefCounted
## Interface for offline spell-check providers.
##
## Providers own dictionaries and suggestions. [SpellCheckSession] owns tokenization, caching, and
## editor-specific exclusions, so another provider can be added without coupling it to the UI.


## Returns whether [param language] can be selected by this provider.
func supports_language(_language: String) -> bool:
	return false


## Selects [param language].
func set_language(_language: String) -> Error:
	return ERR_UNAVAILABLE


## Replaces the words supplied by the user.
func set_custom_words(_words: Array) -> void:
	pass


## Returns whether [param word] is present in the active dictionary.
func is_word_known(_word: String) -> bool:
	return true


## Returns up to [param limit] spelling suggestions for [param word].
func suggest(_word: String, _limit := 5) -> Array[String]:
	return []

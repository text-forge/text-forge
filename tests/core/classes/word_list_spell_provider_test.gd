# GdUnit generated TestSuite
class_name WordListSpellProviderTestSuite
extends GdUnitTestSuite
@warning_ignore('unused_parameter')
@warning_ignore('return_value_discarded')

# TestSuite generated from
const __source = 'res://core/classes/word_list_spell_provider.gd'

var provider: WordListSpellProvider


func before_test() -> void:
	provider = WordListSpellProvider.new()
	provider.register_words("en", ["hello", "sentence", "the", "world"])


func test_registered_words_are_case_insensitive() -> void:
	assert_bool(provider.is_word_known("HELLO")).is_true()


func test_unsupported_language_is_rejected() -> void:
	assert_int(provider.set_language("pl")).is_equal(ERR_DOES_NOT_EXIST)


func test_custom_words_are_merged_with_dictionary() -> void:
	provider.set_custom_words(["TextForge"])
	assert_bool(provider.is_word_known("textforge")).is_true()
	assert_bool(provider.is_word_known("hello")).is_true()


func test_suggestions_include_adjacent_transposition() -> void:
	assert_array(provider.suggest("teh")).contains(["the"])


func test_suggestions_preserve_initial_capital() -> void:
	assert_array(provider.suggest("Helo")).contains(["Hello"])


func test_suggestion_limit_is_respected() -> void:
	provider.register_words("en", ["bat", "cat", "hat", "mat", "pat", "rat"])
	assert_int(provider.suggest("dat", 3).size()).is_equal(3)


func test_bundled_dictionary_can_be_loaded() -> void:
	var bundled := WordListSpellProvider.new()
	assert_int(bundled.register_word_list("en", S.ENGLISH_DICTIONARY)).is_equal(OK)
	assert_bool(bundled.is_word_known("sentence")).is_true()

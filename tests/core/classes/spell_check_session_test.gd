# GdUnit generated TestSuite
class_name SpellCheckSessionTestSuite
extends GdUnitTestSuite
@warning_ignore('unused_parameter')
@warning_ignore('return_value_discarded')

# TestSuite generated from
const __source = 'res://core/classes/spell_check_session.gd'

class CountingProvider:
	extends WordListSpellProvider
	var lookup_count := 0

	func is_word_known(word: String) -> bool:
		lookup_count += 1
		return super.is_word_known(word)


var provider: CountingProvider
var session: SpellCheckSession


func before_test() -> void:
	provider = CountingProvider.new()
	provider.register_words("en", ["a", "hello", "is", "sentence", "text", "the", "this", "world"])
	session = SpellCheckSession.new(provider)


func test_reports_unknown_word_with_position_and_suggestions() -> void:
	var issues := session.check_line("Helo world", 3)
	assert_int(issues.size()).is_equal(1)
	assert_str(issues[0]["word"]).is_equal("Helo")
	assert_int(issues[0]["line"]).is_equal(3)
	assert_int(issues[0]["start_column"]).is_equal(0)
	assert_array(issues[0]["suggestions"]).contains(["Hello"])


func test_unchanged_line_uses_cached_result() -> void:
	session.check_line("hello world", 0)
	var first_count := provider.lookup_count
	session.check_line("hello world", 0)
	assert_int(provider.lookup_count).is_equal(first_count)


func test_changed_line_is_checked_again() -> void:
	session.check_line("hello world", 0)
	var first_count := provider.lookup_count
	session.check_line("hello sentence", 0)
	assert_int(provider.lookup_count).is_greater(first_count)


func test_ignored_word_is_not_reported() -> void:
	session.set_ignored_words(["TextForge"])
	assert_array(session.check_line("TextForge", 0)).is_empty()


func test_all_caps_acronyms_are_not_reported() -> void:
	assert_array(session.check_line("API", 0)).is_empty()


func test_markdown_inline_code_is_not_checked() -> void:
	assert_array(session.check_line("this is `mispelled` text", 0, true)).is_empty()


func test_markdown_multi_backtick_code_is_not_checked() -> void:
	assert_array(session.check_line("this is ``mispelled ` code`` text", 0, true)).is_empty()


func test_markdown_url_is_not_checked() -> void:
	assert_array(session.check_line("https://example.invalid/mispelled", 0, true)).is_empty()


func test_plain_text_url_is_not_checked() -> void:
	assert_array(session.check_line("https://example.invalid/mispelled", 0)).is_empty()


func test_markdown_link_destination_is_not_checked() -> void:
	assert_array(session.check_line("[hello](mispelled-target)", 0, true)).is_empty()


func test_fenced_code_line_is_not_checked() -> void:
	assert_array(session.check_line("mispelled", 1, true, true)).is_empty()


func test_fence_marker_language_is_not_checked() -> void:
	assert_array(session.check_line("```gdscript", 0, true)).is_empty()


func test_fence_state_is_calculated_before_line() -> void:
	var lines := PackedStringArray(["```", "mispelled", "```", "mispelled"])
	assert_bool(SpellCheckSession.is_fenced_before(lines, 1)).is_true()
	assert_bool(SpellCheckSession.is_fenced_before(lines, 3)).is_false()


func test_invalidate_from_preserves_earlier_results() -> void:
	session.check_line("mispelled", 0)
	session.check_line("anotherbadword", 1)
	session.invalidate_from(1)
	assert_int(session.get_issues().size()).is_equal(1)


func test_get_issues_in_range_only_returns_visible_lines() -> void:
	session.check_line("firstbadword", 0)
	session.check_line("secondbadword", 1)
	assert_int(session.get_issues_in_range(1, 1).size()).is_equal(1)

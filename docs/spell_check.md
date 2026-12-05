# Spell Check

Text Forge can check spelling locally while you edit plain-text and Markdown files. The bundled
English dictionary is read from the application itself; your document is not sent to a service.

Misspelled words receive a dashed underline after the normal typing pause. Put the caret inside an
underlined word and open the editor context menu, then choose **Spelling** to:

- replace it with a suggestion;
- ignore that word; or
- add it to your custom dictionary.

The submenu is a native editor menu, so it also works with keyboard context-menu navigation.

## Preferences

Open **Settings > Preferences** and find the **Spell Check** section. You can:

- turn checking on or off;
- choose a language code (the first bundled provider supports `en`);
- edit the list of checked file extensions (`txt`, `md`, and `markdown` by default);
- edit custom dictionary words; and
- clear or edit ignored words.

The language setting is provider-based so future language packs can be added without changing the
editor integration.

## Markdown

Markdown prose is checked, but fenced code blocks, inline code, URLs, and link destinations are
skipped. This keeps code identifiers and addresses from producing distracting markers.

## Dictionary attribution

The bundled common-English word list combines SCOWL frequency tiers 10 and 20 from the SCOWL-derived
[`wordlist-english`](https://github.com/jacksonrayhamilton/wordlist-english) project. Its copyright
and license notice is distributed at `data/dictionaries/SCOWL-Copyright`.

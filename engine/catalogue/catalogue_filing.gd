class_name CatalogueFiling
extends RefCounted
## Build 029: the card catalogue's filing rules, from the Build 023 laboratory
## (labs/card_catalogue/lab/filing.gd), unchanged. How a heading is reduced to the key a card is filed under, and which
## guide (letter tab) it stands behind. Deterministic and independent of locale.
##
## The key is lower case, with accents folded (é → e, æ → ae), punctuation and curly
## quotes dropped (O'Hara → ohara), dashes and "&" read as word breaks / "and", runs of
## spaces collapsed, and one leading article ("the", "a", "an") moved out of the way,
## as library filing has long done. Numerals file before letters.

const ARTICLES: PackedStringArray = ["the ", "a ", "an "]
const FOLD := {
	"à": "a", "á": "a", "â": "a", "ä": "a", "ã": "a", "å": "a", "æ": "ae",
	"ç": "c", "è": "e", "é": "e", "ê": "e", "ë": "e", "ì": "i", "í": "i", "î": "i", "ï": "i",
	"ñ": "n", "ò": "o", "ó": "o", "ô": "o", "ö": "o", "õ": "o", "ø": "o", "œ": "oe",
	"ù": "u", "ú": "u", "û": "u", "ü": "u", "ý": "y", "ÿ": "y", "ß": "ss", "ð": "d", "þ": "th",
}
## Guide label for headings that begin with a numeral.
const DIGITS_GUIDE := "0–9"


## Lower case, folded, punctuation removed; words separated by single spaces.
static func words(text: String) -> String:
	var lower := text.to_lower()
	var out := ""
	for i in lower.length():
		var c := lower[i]
		if FOLD.has(c):
			out += FOLD[c]
		elif c == "&":
			out += " and "
		elif (c >= "a" and c <= "z") or (c >= "0" and c <= "9"):
			out += c
		elif c in [" ", "\t", "\n", "-", "–", "—", "/", ",", ":", ";", ".", "(", ")"]:
			out += " "
		# Anything else (apostrophes, quotes, other marks) is dropped without a break.
	var parts := out.split(" ", false)
	return " ".join(parts)


## The filing key: words() with one leading article removed.
static func key(text: String) -> String:
	var w := words(text)
	for article in ARTICLES:
		if w.begins_with(article) and w.length() > article.length():
			return w.substr(article.length())
	return w


## The guide a key stands behind: an upper-case letter, DIGITS_GUIDE, or "" for empty.
static func guide(filing_key: String) -> String:
	if filing_key.is_empty():
		return ""
	var c := filing_key[0]
	if c >= "0" and c <= "9":
		return DIGITS_GUIDE
	return c.to_upper()


## Every guide in order, as drawn on the drawer fronts.
static func all_guides() -> PackedStringArray:
	var guides: PackedStringArray = [DIGITS_GUIDE]
	for code in range(65, 91):
		guides.append(String.chr(code))
	return guides


## Whether every word of the query begins some word of the text (both filed by words()).
static func matches(query: String, text: String) -> bool:
	var q := words(query).split(" ", false)
	if q.is_empty():
		return false
	var t := words(text).split(" ", false)
	for term in q:
		var found := false
		for word in t:
			if word.begins_with(term):
				found = true
				break
		if not found:
			return false
	return true

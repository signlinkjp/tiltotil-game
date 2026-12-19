extends RefCounted
# v8: 12-language UI table. Japanese and English come from the call sites
# (tr2(ja, en) / _tr(ja, en)) so existing ja/en text stays the source of truth;
# the other 10 languages are looked up by the English source string.
const Data = preload("res://scripts/i18n_data.gd")
const LANGS := ["ja", "en", "ko", "zh-Hans", "zh-Hant", "es", "fr", "de", "pt", "vi", "id", "th"]
const LABELS := {
	"ja": "日本語", "en": "English", "ko": "한국어", "zh-Hans": "简体中文", "zh-Hant": "繁體中文",
	"es": "Español", "fr": "Français", "de": "Deutsch", "pt": "Português", "vi": "Tiếng Việt",
	"id": "Bahasa Indonesia", "th": "ไทย",
}
const ORDER := ["ko", "zh-Hans", "zh-Hant", "es", "fr", "de", "pt", "vi", "id", "th"]

static func normalize(lang: String) -> String:
	return lang if lang in LANGS else "ja"

static func is_supported(lang: String) -> bool:
	return lang in LANGS

static func labels() -> Array:
	var out: Array = []
	for l in LANGS:
		out.append(LABELS[l])
	return out

static func codes() -> Array:
	return LANGS.duplicate()

static func t(ja: String, en: String, lang: String) -> String:
	var l := normalize(lang)
	if l == "ja":
		return ja
	if l == "en":
		return en
	var row: Array = Data.STRINGS.get(en, [])
	var idx := ORDER.find(l)
	if idx < 0 or idx >= row.size():
		return en
	var out := String(row[idx])
	return out if out != "" else en

static func has(en: String) -> bool:
	return Data.STRINGS.has(en)

static func row_for(en: String) -> Array:
	return Data.STRINGS.get(en, [])

static func key_count() -> int:
	return Data.STRINGS.size()

# True when the font or any of its fallbacks has a glyph for the character.
static func font_has_glyph(font: Font, cp: int) -> bool:
	var f: Font = font
	while f != null:
		if f.has_char(cp):
			return true
		var fb: Array = f.fallbacks
		if fb.is_empty():
			return false
		var found := false
		for sub in fb:
			if sub is Font and font_has_glyph(sub, cp):
				found = true
				break
		return found
	return false

static func glyphs_ok(font: Font, text: String) -> bool:
	for ch in text:
		if ch == "\n" or ch == " " or ch == "\t":
			continue
		if not font_has_glyph(font, ch.unicode_at(0)):
			return false
	return true

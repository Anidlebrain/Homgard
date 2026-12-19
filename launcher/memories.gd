extends "res://world/story_panel.gd"

# ItemList and Label translate when drawing, but get_item_text() still returns
# the original key used by the game for selection, filters and save references.
var titles_zh := Translation.new()
var fields_zh := {}
var han_query := RegEx.create_from_string("[一-鿿㐀-䶿]")

func _enter_tree():
	var book = JSON.parse_string(FileAccess.get_file_as_string("res://world/data/comp_data.json"))
	load_chinese(book)
	TranslationServer.add_translation(titles_zh)

func _exit_tree():
	TranslationServer.remove_translation(titles_zh)

func load_chinese(book: Dictionary):
	titles_zh.locale = TranslationServer.get_locale()
	var markup := RegEx.create_from_string("\\[/?[ib]\\]")
	for key in book:
		var parts = book[key].body.split("[/b][p] [p]",true,1)
		var title = parts[0].trim_prefix("[b]")
		titles_zh.add_message(key,title)
		fields_zh[key] = [title, markup.sub(parts[1],"",true).replace("[p]"," "),
				markup.sub(book[key].source,"",true).replace("[p]"," ")]

func story_panel_init():
	super.story_panel_init()
	index_chinese()

func index_chinese():
	# Keep original time data and English tokens untouched in the shared index.
	comp_data_norm = comp_data_norm.duplicate(true)
	for key in fields_zh:
		var entry = comp_data_norm[key]
		entry.title_tokens.append(fields_zh[key][0])
		entry.body_tokens.append(fields_zh[key][1])
		entry.source_tokens.append(fields_zh[key][2])

func score_tokens(entry_tokens: Array, query_tokens: Array) -> int:
	# The base panel applies unlock checks, field weights and region/time filters.
	var points := 0
	for term in query_tokens:
		if han_query.search(term):
			if not entry_tokens.is_empty() and entry_tokens.back().contains(term):
				points += 1
		elif entry_tokens.has(term):
			points += 1
	return points

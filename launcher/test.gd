extends SceneTree
func _initialize():
	var result := check_pack()
	if result == 0:
		var report := FileAccess.open(OS.get_cmdline_user_args()[0].path_join("pass.txt"),FileAccess.WRITE)
		if report:
			report.store_string("834")
			report.close()
		else:
			result=12
	quit(result)

func check_pack() -> int:
	var patch = JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0].path_join("zh.json")))
	for path in patch.scripts:
		var script = ResourceLoader.load("res://"+path.trim_suffix("c"))
		if not script or not script.can_instantiate():
			return 17
	for stem in patch.scenes:
		var scene = load("res://"+stem+".tscn")
		if not scene or not scene.can_instantiate():
			return 18
		var instance = scene.instantiate()
		var ok := true
		if stem == "ui/main_menu":
			ok = instance.get_node("buttons_main/settings").text == "设置"
			for key in ["menu","return","help","undo","redo"]:
				var button = instance.get_node("buttons_settings/controls/controls/"+key+"/"+key)
				ok = ok and button.action == key
		if stem == "ui/help_panel":
			ok = instance.get_node("buttons/mana_mat").button_text == "魔力矩阵 I"
			ok = ok and instance.get_node("entry_panel").has_method("cells")
			for name in ["mana_mat","solv_tech","cell_type_1","cell_type_2","nav","comp","aeth"]:
				var tex = load("res://ui/help/help_"+name+".png")
				ok = ok and tex and tex.get_size() == Vector2(1300,940)
		if stem == "ui/system_message":
			ok = instance.get_node("message").has_method("block")
		if stem == "ui/ui_world":
			ok = verify_search(instance.get_node("story_panel"))
		if stem in ["ui/tutorial/intro","ui/tutorial/story_node"]:
			ok = instance.get_node("skip_button/skip_prog_bar").get_script() != null
			ok = ok and instance.get_node("background_1/speed_info/mouse").get_script() != null
		if stem == "ui/tutorial/tut_skip_button":
			ok = instance.get_node("skip_prog_bar").get_script() != null
		instance.free()
		if not ok:
			printerr("Failed scene verification: ",stem)
			return 18
	var locations = JSON.parse_string(FileAccess.get_file_as_string("res://world/data/map_data.json"))
	var count := 0
	for region in locations:
		for area in locations[region]:
			for point in locations[region][area]:
				if locations[region][area][point].name != patch.places[region][area][point]:
					return 18
				count += 1
	if count != 965:
		return 18
	var comp = JSON.parse_string(FileAccess.get_file_as_string("res://world/data/comp_data.json"))
	if not comp is Dictionary or comp.size()!=834:
		return 17
	var han := RegEx.new()
	han.compile("[一-鿿]")
	for k in comp:
		if not comp[k].body.begins_with("[b]") or not han.search(comp[k].body) or patch.stories[k.sha256_text()] != [comp[k].body,comp[k].source]:
			return 17
	var font = load("res://ui/fonts/Barlow_Semi_Condensed/BarlowSemiCondensed-Regular.ttf")
	if not font or font.fallbacks.is_empty() or not font.fallbacks[0].has_char("简".unicode_at(0)):
		return 14
	return 0

func verify_search(panel) -> bool:
	if not panel.has_method("index_chinese"):
		return false
	var book = JSON.parse_string(FileAccess.get_file_as_string("res://world/data/comp_data.json"))
	panel.load_chinese(book)
	panel.comp_data_norm = JSON.parse_string(FileAccess.get_file_as_string("res://world/data/comp_data_norm.json"))
	panel.index_chinese()
	panel.text_filtered = true
	var key := "The Pandemonium"
	if panel.titles_zh.get_message(key) != "万魔之乱":
		return false
	# Exercise the game's own filtering code, including its locked state.
	for example in [["title","万魔"],["title","Pandemonium"],["content","凶险"],["source","管理员"]]:
		panel.text_filter_types = [example[0]]
		panel.search_text = example[1]
		var found = panel.get_filtered_stories_text([[key,0,[],null,1.0],[key,0,[],null,0.0]])
		if found.size()!=1 or found[0][4]!=1.0:
			printerr("Search check failed ",example)
			return false
	panel.text_filter_types = ["title"]
	panel.search_text = "管理员"
	return panel.get_filtered_stories_text([[key,0,[],null,1.0]]).is_empty()

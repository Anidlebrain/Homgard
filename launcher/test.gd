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
		instance.free()
		if not ok:
			printerr("Failed scene verification: ",stem)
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

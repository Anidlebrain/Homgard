extends SceneTree

var folder: String
var records := PackedStringArray()

func put32(arr: PackedByteArray, n: int):
	var ptr := arr.size()
	arr.resize(ptr+4)
	arr.encode_u32(ptr,n)

func replace_lines(path: String, edits: Array) -> PackedByteArray:
	var src := FileAccess.get_file_as_bytes("res://" + path)
	if src.size() < 12 or src.slice(0,4).get_string_from_ascii() != "GDSC":
		return PackedByteArray()
	var raw := src.slice(12).decompress(src.decode_u32(8),FileAccess.COMPRESSION_ZSTD)
	var updated := PackedByteArray()
	var prev := 0
	for edit in edits:
		var a := int(edit[0])
		var b := int(edit[1])
		if a < prev or b > raw.size() or b < a+8 or raw.decode_u32(a) != 4:
			return PackedByteArray()
		if b-a != 8 + ((int(raw.decode_u32(a+4))+3) & ~3):
			return PackedByteArray()
		var txt := str(edit[2]).to_utf8_buffer()
		updated.append_array(raw.slice(prev,a))
		put32(updated,4)
		put32(updated,txt.size())
		updated.append_array(txt)
		while updated.size()%4 != 0:
			updated.append(0)
		prev=b
	updated.append_array(raw.slice(prev))
	var out := src.slice(0,8)
	put32(out,updated.size())
	out.append_array(updated.compress(FileAccess.COMPRESSION_ZSTD))
	if out.slice(12).decompress(updated.size(),FileAccess.COMPRESSION_ZSTD) != updated:
		return PackedByteArray()
	return out

func save_blob(key: String, data: PackedByteArray) -> bool:
	if data.is_empty():
		return false
	var file := FileAccess.open(folder.path_join(str(records.size())+".dat"),FileAccess.WRITE)
	if not file:
		return false
	file.store_buffer(data)
	file.close()
	records.append(key)
	return true

# Only rewrite references held by display properties. A single variant may
# also be used by an input action, e.g. the "return" button and its binding.
func translate_scene(stem: String, info: Dictionary, overlays: Dictionary) -> bool:
	var original = load("res://"+stem+".tscn")
	var state = original.get_state()
	var data: Dictionary = original._bundled
	var nodes: PackedInt32Array = data.nodes
	var used := {}
	var pos := 0
	var targets := {}
	match stem:
		"ui/help_panel": targets["./entry_panel"]="rules"
		"ui/system_message": targets["./message"]="rules"
		"ui/ui_world": targets["./story_panel"]="memories"
		"ui/tutorial/tut_skip_button": targets["./skip_prog_bar"]="skip"
		"ui/tutorial/intro","ui/tutorial/story_node":
			targets["./skip_button/skip_prog_bar"]="skip"
			for key in ["mouse","mouse_up","mouse_down"]:
				targets["./background_1/speed_info/"+key]="speed"
	for i in state.get_node_count():
		var count := nodes[pos+5]
		var path := str(state.get_node_path(i))
		var script_at := -1
		if count != state.get_node_property_count(i):
			return false
		for j in count:
			var at := pos+6+j*2
			var prop := str(state.get_node_property_name(i,j))
			var id := str(nodes[at+1])
			if prop == "script" and targets.has(path):
				if targets[path] != "memories" or state.get_node_property_value(i,j).resource_path != "res://world/story_panel.gd":
					return false
				script_at = at+1
			if not (prop in ["text","placeholder_text","tooltip_text","button_text"] or (prop.begins_with("popup/item_") and prop.ends_with("/text"))):
				continue
			if not info.values.has(id):
				continue
			if not state.get_node_property_value(i,j) is String:
				return false
			if not used.has(id):
				used[id] = data.variants.size()
				data.variants.append(info.values[id])
			nodes[at+1] = used[id]
		if targets.has(path):
			var script := GDScript.new()
			script.source_code = overlays[targets[path]]
			if script.reload()!=OK or data.names.find("script") < 0:
				return false
			if script_at >= 0:
				nodes[script_at]=data.variants.size()
			else:
				if targets[path]=="memories":
					return false
				nodes.insert(pos+6,data.variants.size())
				nodes.insert(pos+6,data.names.find("script"))
				nodes[pos+5]+=1
				count+=1
			data.variants.append(script)
			targets.erase(path)
		pos+=7+count*2+nodes[pos+6+count*2]
	if pos!=nodes.size() or used.size()!=info.values.size() or not targets.is_empty():
		printerr(stem," incomplete scene ",used.size(),"/",info.values.size())
		return false
	data.nodes=nodes
	var result := PackedScene.new()
	result._bundled=data
	var temp := folder.path_join(str(records.size())+".scn")
	if ResourceSaver.save(result,temp,ResourceSaver.FLAG_COMPRESS)!=OK:
		return false
	return save_blob(info.path,FileAccess.get_file_as_bytes(temp))

func generate() -> int:
	var patch = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("zh.json")))
	var key := "world/data/comp_data.json"
	var comp = JSON.parse_string(FileAccess.get_file_as_string("res://"+key))
	if not patch is Dictionary or not comp is Dictionary or comp.size()!=834 or patch.stories.size()!=834:
		return 11
	for title in comp:
		var id = title.sha256_text()
		if not patch.stories.has(id):
			return 11
		var row = patch.stories[id]
		comp[title]["body"]=row[0]
		comp[title]["source"]=row[1]
	if not save_blob(key,JSON.stringify(comp,"",false).to_utf8_buffer()):
		return 12
	key = "world/data/map_data.json"
	var locations = JSON.parse_string(FileAccess.get_file_as_string("res://"+key))
	for region in locations:
		for area in locations[region]:
			for point in locations[region][area]:
				locations[region][area][point]["name"] = patch.places[region][area][point]
	if not save_blob(key,JSON.stringify(locations,"",false).to_utf8_buffer()):
		return 12
	for name in patch.scripts:
		if not save_blob(name,replace_lines(name,patch.scripts[name])):
			return 13
	for stem in patch.scenes:
		if not translate_scene(stem,patch.scenes[stem],patch.overlays):
			return 18
	var cn := SystemFont.new()
	cn.font_names=PackedStringArray(["Microsoft YaHei","Noto Sans SC","SimHei"])
	cn.allow_system_fallback=true
	if not cn.has_char("简".unicode_at(0)) or not cn.has_char("体".unicode_at(0)):
		return 14
	var path := ".godot/imported/"
	var dir := DirAccess.open("res://"+path)
	if not dir:
		return 15
	for name in dir.get_files():
		if not name.ends_with(".fontdata"):
			continue
		var font = ResourceLoader.load("res://"+path+name,"FontFile",ResourceLoader.CACHE_MODE_IGNORE)
		if not font is FontFile:
			return 15
		font.fallbacks=[cn] as Array[Font]
		var temp := folder.path_join(str(records.size())+".res")
		if ResourceSaver.save(font,temp,ResourceSaver.FLAG_COMPRESS)!=OK:
			return 15
		if not save_blob(path+name,FileAccess.get_file_as_bytes(temp)):
			return 15
	if records.size()!=28+patch.scripts.size()+patch.scenes.size():
		return 16
	var log_file := FileAccess.open(folder.path_join("list.txt"),FileAccess.WRITE)
	if not log_file:
		return 12
	log_file.store_string("\n".join(records))
	log_file.close()
	return 0

func _initialize():
	folder = OS.get_cmdline_user_args()[0]
	quit(generate())

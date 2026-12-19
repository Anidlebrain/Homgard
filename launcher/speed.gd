extends TextureRect

var face := SystemFont.new()

func _ready():
	face.font_names = PackedStringArray(["Microsoft YaHei","Noto Sans SC","SimHei"])
	face.font_weight = 700

func _draw():
	var part := texture.resource_path.get_file()
	for left in [true,false]:
		if (left and part == "tut_slow_down.png") or (not left and part == "tut_speed_up.png"):
			continue
		var box := Rect2(1 if left else 405,62,267 if left else 333,73)
		draw_rect(box,Color("684934") if part == "tut_speed_full.png" else Color("9325bf"))
		var baseline := box.position + Vector2(0,36+face.get_ascent(46)-face.get_height(46)*0.5)
		draw_string(face,baseline,"左键加速" if left else "右键减速",HORIZONTAL_ALIGNMENT_CENTER,box.size.x,46,Color("fff0d0"))

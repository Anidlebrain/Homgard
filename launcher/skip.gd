extends TextureProgressBar

var face := SystemFont.new()
var caption := ""

func _ready():
	face.font_names = PackedStringArray(["Microsoft YaHei","Noto Sans SC","SimHei"])
	face.font_weight = 700
	match texture_under.resource_path.get_file():
		"tut_skip_prog_0.png": caption = "跳过序章"
		"tut_skip2_prog_0.png": caption = "跳过教程"
		"tut_skip3_prog_0.png": caption = "跳过剧情"
	var button = get_node("../b_skip")
	# Keep the original click mask, focus, hotkeys and hold animation.
	button.texture_hover = null
	button.texture_pressed = null
	button.mouse_entered.connect(queue_redraw)
	button.mouse_exited.connect(queue_redraw)
	value_changed.connect(func(_value): queue_redraw())

func _draw():
	if caption.is_empty():
		return
	var box := Rect2(38,36,texture_under.get_width()-76,90)
	draw_rect(box,Color("342047") if get_node("../b_skip").is_hovered() else Color("211931"))
	draw_rect(Rect2(box.position,Vector2(box.size.x*ratio,box.size.y)),Color("96219c"))
	var pos := box.position + Vector2(0,46+face.get_ascent(54)-face.get_height(54)*0.5)
	draw_string_outline(face,pos,caption,HORIZONTAL_ALIGNMENT_CENTER,box.size.x,54,6,Color("120c1e"))
	draw_string(face,pos,caption,HORIZONTAL_ALIGNMENT_CENTER,box.size.x,54,Color("ffe3a1"))

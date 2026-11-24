extends Control

signal seek(seconds: float)

const Data = preload("lab_data.gd")
const LEFT := 126.0
const TRACK := 18.0
const CONTENT_TOP := 35.0
const COLORS := [Color("#88ddec"), Color("#91a2f8"), Color("#d6ba79"), Color("#8ed5a4"), Color("#c4a5f0")]

var project: Dictionary
var starts: PackedFloat32Array
var selected := Vector2i(-1, -1)
var time := 0.0
var _dragging := false


func _ready() -> void:
	custom_minimum_size.y = CONTENT_TOP + 4.0 * TRACK + 6.0
	mouse_default_cursor_shape = Control.CURSOR_HSIZE
	tooltip_text = "Clique ou arraste para ir a um instante."


func _draw() -> void:
	if project.is_empty():
		return
	var font := get_theme_default_font()
	var total := maxf(starts[-1], 0.01)
	var width := maxf(size.x - LEFT - 12.0, 20.0)
	draw_rect(Rect2(0, 0, size.x, size.y), Color("#141c27"))
	draw_string(font, Vector2(12, 21), "%.3f s" % time, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#c4dae8"))
	for phase in Data.PHASES.size():
		var x := LEFT + width * starts[phase] / total
		var end := LEFT + width * starts[phase + 1] / total
		if end - x < 2.0:
			continue
		var color: Color = Data.PHASE_COLORS[phase]
		draw_rect(Rect2(x, 7, end - x - 1.0, 23), color.darkened(0.74))
		draw_rect(Rect2(x, 7, end - x - 1.0, 2), color)
		if end - x > 40.0:
			draw_string(font, Vector2(x + 5, 24), Data.PHASES[phase], HORIZONTAL_ALIGNMENT_LEFT, end - x - 8.0, 11, color)
		draw_line(Vector2(x, 31), Vector2(x, size.y - 3.0), Color("#293747"))

	var rows: Array[Vector2i] = []
	var selected_index := -1
	for group_index in project.groups.size():
		for layer_index in project.groups[group_index].layers.size():
			var id := Vector2i(group_index, layer_index)
			if id == selected:
				selected_index = rows.size()
			rows.append(id)
	var first := clampi(selected_index - 2, 0, maxi(0, rows.size() - 4))
	for index in range(first, mini(rows.size(), first + 4)):
		var id := rows[index]
		var group: Dictionary = project.groups[id.x]
		var layer: Dictionary = group.layers[id.y]
		var y := CONTENT_TOP + float(index - first) * TRACK
		var color: Color = COLORS[id.x % COLORS.size()]
		var is_visible: bool = layer.enabled and group.enabled
		draw_rect(Rect2(0, y, size.x, TRACK - 1.0), Color("#263a4c") if id == selected else Color("#182330"))
		draw_string(font, Vector2(12, y + 12), str(layer.name), HORIZONTAL_ALIGNMENT_LEFT, LEFT - 18.0,
			11, color if is_visible else Color("#8090a0"))
		var span := Data.layer_span(layer, starts)
		var x := LEFT + width * span.x / total
		var end := LEFT + width * span.y / total
		draw_rect(Rect2(x, y + 3.0, maxf(2.0, end - x), TRACK - 7.0), color if is_visible else color.darkened(0.66))
	var cursor := LEFT + width * time / total
	draw_line(Vector2(cursor, 4), Vector2(cursor, size.y - 3.0), Color("#f8f3de"), 1.5)


func _gui_input(event: InputEvent) -> void:
	if starts.is_empty():
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = event.pressed
		if _dragging:
			_seek_at(event.position.x)
		accept_event()
	elif event is InputEventMouseMotion and _dragging:
		_seek_at(event.position.x)
		accept_event()


func _seek_at(x: float) -> void:
	var fraction := clampf((x - LEFT) / maxf(20.0, size.x - LEFT - 12.0), 0.0, 1.0)
	seek.emit(fraction * starts[-1])

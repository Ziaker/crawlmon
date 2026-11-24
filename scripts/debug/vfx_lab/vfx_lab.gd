extends Control

const Data = preload("lab_data.gd")
const Meshes = preload("lab_meshes.gd")
const Stage = preload("lab_stage.gd")
const Timeline = preload("lab_timeline.gd")
const MODEL_EXTENSIONS := ["glb", "gltf", "obj", "mesh", "tscn", "res", "tres"]
const BG := Color("#0e141d")
const PANEL := Color("#18212d")
const LINE := Color("#2c3b4c")
const TEXT := Color("#e1e9ed")
const MUTED := Color("#9aafc0")
const ACCENT := Color("#90e0ea")
const FONT_SIZE := 14
const HISTORY_LIMIT := 45

var _project: Dictionary
var _starts: PackedFloat32Array
var _selection := Vector2i(1, 0)
var _solo := Vector2i(-1, -1)
var _time := 0.92
var _speed := 1.0
var _playing := false
var _loop := true
var _mirrored := false
var _inspector_tab := 0
var _camera_values := {"yaw": 7.0, "pitch": 15.0, "zoom": 7.7}
var _rig_values := {"distance": 6.8, "attacker": 1.60, "target": 2.0}
var _saved_path := ""
var _test_session := false
var _history: Array[Dictionary] = []
var _future: Array[Dictionary] = []
var _model_paths: PackedStringArray
var _sheet_paths: PackedStringArray
var _tree: Tree
var _timeline: Control
var _stage: Node3D
var _view: SubViewportContainer
var _viewport: SubViewport
var _inspector: VBoxContainer
var _property_scroll: ScrollContainer
var _header_title: LineEdit
var _status: Label
var _view_status: Label
var _phase_status: Label
var _layer_count: Label
var _play_button: Button
var _mirror_button: Button
var _solo_button: Button
var _undo_button: Button
var _redo_button: Button
var _preset_button: MenuButton
var _model_dialog: FileDialog
var _picker_layer := {}
var _rebuilding := false
var _actor_markers: Array[Label] = []


func _ready() -> void:
	theme = _make_theme()
	_test_session = "--test-vfx-lab" in OS.get_cmdline_user_args()
	_project = Data.demonstration()
	var draft := Data.load_project(Data.PRESET_DIR.path_join(".rascunho.json"))
	if not _test_session and not draft.is_empty() and not "--fresh" in OS.get_cmdline_user_args():
		_project = draft
		_saved_path = Data.draft_target()
		_selection = Vector2i(0, -1)
	_model_paths = Meshes.assets("res://assets/vfx", PackedStringArray(["glb", "gltf", "obj", "mesh", "tscn"]))
	_sheet_paths = Meshes.assets("res://assets/vfx", PackedStringArray(["png", "webp"]))
	_build_layout()
	_sync_timing()
	_sync_tree()
	_show_inspector()
	_rebuild_preset_menu()
	_undo_button.disabled = true
	_redo_button.disabled = true
	_update_camera()


func _process(delta: float) -> void:
	if not _playing:
		return
	var stop := _starts[-1]
	_time += delta * _speed
	if _time >= stop:
		if _loop and stop > 0.001:
			_time = fposmod(_time, stop)
		else:
			_time = stop
			_toggle_play(false)
	_update_preview()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and not _project.is_empty():
		_save_draft()


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.ctrl_pressed and event.keycode == KEY_Z:
		_redo() if event.shift_pressed else _undo()
	elif event.ctrl_pressed and event.keycode == KEY_Y:
		_redo()
	elif event.ctrl_pressed and event.keycode == KEY_S:
		_save_preset()
	elif event.keycode == KEY_SPACE:
		_toggle_play()
	else:
		return
	get_viewport().set_input_as_handled()


func _build_layout() -> void:
	var background := ColorRect.new()
	background.color = BG
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margin := MarginContainer.new()
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 11)
	var main := _column(margin, 8)
	var header := _panel(main, BG, 2)
	var head := _row(header, 10)
	var title := _label("Crawlmon  /  VFX Lab", 23, TEXT)
	head.add_child(title)
	title.custom_minimum_size.x = 241
	_header_title = _entry(head, "", "Nome do preset")
	_header_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_header_title.text = _project.title
	_commit_text(_header_title, func(value: String): _project.title = value if not value.is_empty() else "Novo VFX")
	_undo_button = _button(head, "↶", _undo, "Desfazer (Ctrl+Z)")
	_redo_button = _button(head, "↷", _redo, "Refazer (Ctrl+Shift+Z)")
	_button(head, "Novo", _new_project)
	_preset_button = MenuButton.new()
	_preset_button.text = "Presets ▾"
	head.add_child(_preset_button)
	_preset_button.get_popup().id_pressed.connect(_open_preset)
	var save := _button(head, "Salvar preset", _save_preset, "Salvar na pasta de presets (Ctrl+S)")
	_emphasize(save)

	var workspace := HBoxContainer.new()
	workspace.add_theme_constant_override("separation", 8)
	workspace.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main.add_child(workspace)
	var layers := _column(_panel(workspace, PANEL, 9), 7)
	layers.custom_minimum_size.x = 229
	_build_layers(layers)

	var view_column := _column(_panel(workspace, PANEL, 7, true), 6)
	_build_view(view_column)

	var right := _column(_panel(workspace, PANEL, 8), 6)
	right.custom_minimum_size.x = 333
	var right_head := _row(right, 6)
	right_head.add_child(_label("Propriedades", 17, TEXT))
	_spacer(right_head)
	_button(right_head, "Palco", _show_stage_settings, "Câmera, luz ambiente e manequins")
	_property_scroll = ScrollContainer.new()
	_property_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_property_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(_property_scroll)
	_inspector = _column(_property_scroll, 7)
	_inspector.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	_build_transport(main)
	_model_dialog = FileDialog.new()
	_model_dialog.title = "Escolher modelo 3D do projeto"
	_model_dialog.access = FileDialog.ACCESS_RESOURCES
	_model_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_model_dialog.filters = PackedStringArray(["*.glb, *.gltf, *.obj, *.mesh, *.tscn, *.tres, *.res ; Modelos estáticos"])
	add_child(_model_dialog)
	_model_dialog.file_selected.connect(_on_model_file)


func _build_layers(parent: VBoxContainer) -> void:
	var head := _row(parent, 4)
	head.add_child(_label("Camadas", 18, TEXT))
	_spacer(head)
	_layer_count = _label("", 12, MUTED)
	head.add_child(_layer_count)
	var actions := _row(parent, 5)
	_button(actions, "+ Grupo", _add_group)
	var add_layer := _button(actions, "+ Camada", _add_layer)
	_emphasize(add_layer)
	_tree = Tree.new()
	_tree.hide_root = true
	_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tree.set_column_expand(0, true)
	_tree.item_selected.connect(_on_tree_selected)
	_tree.allow_reselect = true
	parent.add_child(_tree)
	var sorting := _row(parent, 4)
	_button(sorting, "↑", _move_selection.bind(-1), "Subir na ordem")
	_button(sorting, "↓", _move_selection.bind(1), "Descer na ordem")
	_button(sorting, "Duplicar", _duplicate_selection)
	_button(sorting, "Excluir", _remove_selection)
	var second := _row(parent, 4)
	_button(second, "Visível", _toggle_visibility, "Mostrar ou ocultar camada ou grupo")
	_solo_button = _button(second, "Solo", _toggle_solo, "Prévia isolada da seleção", true)
	_button(second, "Travar", _toggle_lock, "Travar ou liberar a edição da camada")


func _build_view(parent: VBoxContainer) -> void:
	var bar := _row(parent, 5)
	_view_status = _label("Prévia 3D", 16, TEXT)
	bar.add_child(_view_status)
	_spacer(bar)
	_button(bar, "3/4", _camera_preset.bind(7.0, 15.0), "Perspectiva de três quartos")
	_button(bar, "Lado", _camera_preset.bind(0.0, 2.0))
	_button(bar, "Topo", _camera_preset.bind(0.0, 85.0))
	_button(bar, "Frente", _camera_preset.bind(90.0, 4.0))
	_mirror_button = _button(bar, "Espelhar", _set_mirror, "Trocar o lado do atacante e do alvo", true)

	_view = SubViewportContainer.new()
	_view.stretch = true
	_view.clip_contents = true
	_view.custom_minimum_size = Vector2(455.0, 220.0)
	_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(_view)
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport.msaa_3d = Viewport.MSAA_2X
	_view.add_child(_viewport)
	_stage = Stage.new()
	_viewport.add_child(_stage)
	_view.resized.connect(_position_markers)
	for role in ["ATACANTE", "ALVO"]:
		var marker := _label(role, 11, Color("#b2c7d3"))
		marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_view.add_child(marker)
		_actor_markers.append(marker)
	_phase_status = _label("", 12, MUTED)
	parent.add_child(_phase_status)


func _build_transport(parent: VBoxContainer) -> void:
	var deck := _column(_panel(parent, PANEL, 6), 4)
	var row := _row(deck, 5)
	row.add_child(_label("Linha do tempo", 16, TEXT))
	_button(row, "↤", _seek.bind(0.0), "Voltar ao início")
	_play_button = _button(row, "Reproduzir", _toggle_play)
	_play_button.custom_minimum_size.x = 96
	_emphasize(_play_button)
	_button(row, "−1 q", _step_frame.bind(-1.0), "Voltar um quadro a 60 fps")
	_button(row, "+1 q", _step_frame.bind(1.0), "Avançar um quadro a 60 fps")
	var loop := _button(row, "Loop", func(): _loop = not _loop, "", true)
	loop.button_pressed = _loop
	var speed := _row(row, 4)
	speed.custom_minimum_size.x = 252
	_slider(speed, "Velocidade", _speed, 0.05, 2.0, 0.05, func(value: float): _speed = value, "×", false)
	_spacer(row)
	_button(row, "Duração das fases", _show_phase_settings)
	_timeline = Timeline.new()
	_timeline.seek.connect(_seek)
	deck.add_child(_timeline)
	_status = _label("Prévia independente · efeitos de exemplo editáveis", 12, MUTED)
	parent.add_child(_status)


func _layer() -> Dictionary:
	var group := _group()
	if not group.is_empty() and _selection.y >= 0 and _selection.y < group.layers.size():
		return group.layers[_selection.y]
	return {}


func _group() -> Dictionary:
	if _selection.x >= 0 and _selection.x < _project.groups.size():
		return _project.groups[_selection.x]
	return {}


func _count_layers() -> int:
	var count := 0
	for group in _project.groups:
		count += group.layers.size()
	return count


func _sync_tree() -> void:
	_rebuilding = true
	var collapsed := {}
	var previous := _tree.get_root()
	if previous != null:
		for item in previous.get_children():
			collapsed[item.get_metadata(0).x] = item.collapsed
	_tree.clear()
	var root := _tree.create_item()
	var chosen: TreeItem
	for group_index in _project.groups.size():
		var group: Dictionary = _project.groups[group_index]
		var item := _tree.create_item(root)
		item.set_metadata(0, Vector2i(group_index, -1))
		item.set_text(0, ("◇   " if group.enabled else "○   ") + group.name)
		item.set_custom_color(0, ACCENT if group.enabled else MUTED)
		item.collapsed = collapsed.get(group_index, false) and _selection.x != group_index
		if item.get_metadata(0) == _selection:
			chosen = item
		for layer_index in group.layers.size():
			var layer: Dictionary = group.layers[layer_index]
			var child := _tree.create_item(item)
			child.set_metadata(0, Vector2i(group_index, layer_index))
			var icon := "▪   " if layer.enabled else "○   "
			child.set_text(0, icon + layer.name + ("  · travada" if layer.locked else ""))
			child.set_custom_color(0, TEXT if group.enabled and layer.enabled else MUTED)
			var shape_name: String = Meshes.SHAPES.get(layer.shape, "Forma")
			child.set_tooltip_text(0, layer.model.get_file() if not layer.model.is_empty() else shape_name)
			if child.get_metadata(0) == _selection:
				chosen = child
	if chosen != null:
		chosen.select(0)
	_layer_count.text = str(_count_layers())
	_rebuilding = false


func _on_tree_selected() -> void:
	if _rebuilding:
		return
	var item := _tree.get_selected()
	if item == null:
		return
	_selection = item.get_metadata(0)
	if _solo.x >= 0:
		_solo = _selection
	var layer := _layer()
	if not layer.is_empty():
		var span := Data.layer_span(layer, _starts)
		if not _playing and (_time <= span.x or _time >= span.y):
			_time = lerpf(span.x, span.y, 0.43)
	_show_inspector()
	_update_preview()


func _add_group() -> void:
	if _project.groups.size() >= Data.MAX_GROUPS:
		_status.text = "Limite de %s grupos atingido." % Data.MAX_GROUPS
		return
	_checkpoint()
	_project.groups.append({"name": "Grupo %s" % (_project.groups.size() + 1), "enabled": true, "layers": []})
	_selection = Vector2i(_project.groups.size() - 1, -1)
	_refresh_selection()


func _add_layer() -> void:
	if _count_layers() >= Data.MAX_LAYERS:
		_status.text = "Limite de %s camadas atingido." % Data.MAX_LAYERS
		return
	var group := _group()
	if group.is_empty():
		_selection = Vector2i(0, -1)
		group = _group()
	_checkpoint()
	var layer := Data.new_layer()
	var phase := _phase_at(_time)
	layer.first_phase = phase
	layer.last_phase = phase
	layer.name = "Camada %s" % (_count_layers() + 1)
	group.layers.append(layer)
	_selection.y = group.layers.size() - 1
	var span := Data.layer_span(layer, _starts)
	_time = lerpf(span.x, span.y, 0.43)
	_inspector_tab = 0
	_refresh_selection()


func _duplicate_selection() -> void:
	var group := _group()
	if group.is_empty():
		return
	var layer := _layer()
	var additional: int = group.layers.size() if layer.is_empty() else 1
	if _count_layers() + additional > Data.MAX_LAYERS or (layer.is_empty() and _project.groups.size() >= Data.MAX_GROUPS):
		_status.text = "A cópia ultrapassa o limite de camadas ou grupos."
		return
	_checkpoint()
	var copy := (group if layer.is_empty() else layer).duplicate(true)
	copy.name += " (cópia)"
	if layer.is_empty():
		_selection.x += 1
		_project.groups.insert(_selection.x, copy)
	else:
		copy.locked = false
		_selection.y += 1
		group.layers.insert(_selection.y, copy)
	_refresh_selection()


func _remove_selection() -> void:
	var group := _group()
	var layer := _layer()
	if group.is_empty() or layer.get("locked", false):
		return
	if layer.is_empty() and _project.groups.size() <= 1:
		_status.text = "Mantenha pelo menos um grupo na composição."
		return
	if layer.is_empty():
		for candidate in group.layers:
			if candidate.locked:
				_status.text = "Libere as camadas travadas para excluir o grupo."
				return
	_checkpoint()
	if layer.is_empty():
		_project.groups.remove_at(_selection.x)
		_selection.x = mini(_selection.x, _project.groups.size() - 1)
	else:
		group.layers.remove_at(_selection.y)
		_selection.y = mini(_selection.y, group.layers.size() - 1)
	_refresh_selection()


func _move_selection(step: int) -> void:
	var group := _group()
	var layer := _layer()
	if group.is_empty() or layer.get("locked", false):
		return
	var list: Array = _project.groups if layer.is_empty() else group.layers
	var source := _selection.x if layer.is_empty() else _selection.y
	var destination := source + step
	if destination < 0 or destination >= list.size():
		return
	_checkpoint()
	var record: Dictionary = list.pop_at(source)
	list.insert(destination, record)
	if layer.is_empty():
		_selection.x = destination
	else:
		_selection.y = destination
	_refresh_selection()


func _move_to_group(target: int) -> void:
	var group := _group()
	var layer := _layer()
	if layer.is_empty() or layer.locked or target == _selection.x:
		return
	_checkpoint()
	group.layers.remove_at(_selection.y)
	var new_layers: Array = _project.groups[target].layers
	new_layers.append(layer)
	_selection = Vector2i(target, new_layers.size() - 1)
	_refresh_selection()


func _toggle_visibility() -> void:
	var group := _group()
	var layer := _layer()
	if group.is_empty():
		return
	var item := group if layer.is_empty() else layer
	_checkpoint()
	item.enabled = not item.enabled
	_refresh_selection()


func _toggle_lock() -> void:
	var layer := _layer()
	if layer.is_empty():
		return
	_checkpoint()
	layer.locked = not layer.locked
	_refresh_selection()


func _toggle_solo() -> void:
	_solo = Vector2i(-1, -1) if _solo.x >= 0 else _selection
	_solo_button.set_pressed_no_signal(_solo.x >= 0)
	_update_preview()


func _refresh_selection() -> void:
	if _solo.x >= 0:
		_solo = _selection
	_sync_tree()
	_show_inspector()
	_changed()


func _sync_timing() -> void:
	_starts = Data.phase_starts(_project.phases)
	_time = clampf(_time, 0.0, _starts[-1])


func _phase_at(time: float) -> int:
	for phase in Data.PHASES.size():
		if time < _starts[phase + 1]:
			return phase
	for phase in range(Data.PHASES.size() - 1, -1, -1):
		if _project.phases[phase] > 0.0:
			return phase
	return 0


func _update_preview() -> void:
	_stage.present(_project, _starts, _time, _solo)
	_timeline.project = _project
	_timeline.starts = _starts
	_timeline.time = _time
	_timeline.selected = _selection
	_timeline.queue_redraw()
	_view_status.text = "Prévia 3D  ·  " + ("Espelhada" if _mirrored else "Normal")
	_phase_status.text = "%s   ·   %.3f / %.3f s   ·   %d instâncias visíveis" % [Data.PHASES[_phase_at(_time)], _time, _starts[-1], _stage.active_count()]
	_position_markers()


func _position_markers() -> void:
	if not is_instance_valid(_stage):
		return
	var points: Array[Vector3] = _stage.actor_locations()
	for index in _actor_markers.size():
		var marker := _actor_markers[index]
		marker.visible = _stage.actors_visible()
		if marker.visible and not _stage.camera.is_position_behind(points[index]):
			var point: Vector2 = _stage.camera.unproject_position(points[index])
			marker.position = point - Vector2(marker.size.x * 0.5, 0)


func _seek(value: float) -> void:
	_time = clampf(value, 0.0, _starts[-1])
	_toggle_play(false)
	_update_preview()


func _step_frame(direction: float) -> void:
	_seek(_time + direction / 60.0)


func _toggle_play(force: Variant = null) -> void:
	_playing = (not _playing if force == null else bool(force)) and _starts[-1] > 0.001
	if _playing and _time >= _starts[-1]:
		_time = 0.0
	_play_button.text = "Pausar" if _playing else "Reproduzir"


func _set_mirror() -> void:
	_mirrored = not _mirrored
	_mirror_button.set_pressed_no_signal(_mirrored)
	_update_rig()


func _update_rig() -> void:
	_stage.configure(_mirrored, _rig_values.distance, _rig_values.attacker, _rig_values.target)
	_update_preview()


func _update_camera() -> void:
	_stage.camera_view(_camera_values.yaw, _camera_values.pitch, _camera_values.zoom)
	_update_preview()


func _camera_preset(yaw: float, pitch: float) -> void:
	_camera_values.yaw = yaw
	_camera_values.pitch = pitch
	_update_camera()
	if _inspector_tab == -2:
		_show_stage_settings()


func _history_snapshot() -> Dictionary:
	return {"project": _project.duplicate(true), "selection": _selection, "path": _saved_path}


func _checkpoint() -> void:
	_history.append(_history_snapshot())
	if _history.size() > HISTORY_LIMIT:
		_history.pop_front()
	_future.clear()
	_undo_button.disabled = false
	_redo_button.disabled = true


func _restore(snapshot: Dictionary) -> void:
	_project = snapshot.project
	_selection = snapshot.selection
	_saved_path = snapshot.path
	_solo = Vector2i(-1, -1)
	_solo_button.set_pressed_no_signal(false)
	_header_title.text = _project.title
	_sync_timing()
	_sync_tree()
	_show_inspector()
	_update_preview()
	_schedule_draft()


func _undo() -> void:
	if _history.is_empty():
		return
	_future.append(_history_snapshot())
	_restore(_history.pop_back())
	_undo_button.disabled = _history.is_empty()
	_redo_button.disabled = false
	_status.text = "Alteração desfeita."


func _redo() -> void:
	if _future.is_empty():
		return
	_history.append(_history_snapshot())
	_restore(_future.pop_back())
	_undo_button.disabled = false
	_redo_button.disabled = _future.is_empty()
	_status.text = "Alteração refeita."


func _new_project() -> void:
	_checkpoint()
	_restore({"project": Data.new_project(), "selection": Vector2i(0, -1), "path": ""})
	_status.text = "Composição nova."


func _save_preset() -> void:
	var title := _header_title.text.strip_edges()
	if not title.is_empty() and title != _project.title:
		_checkpoint()
		_project.title = title
	var path := _saved_path
	if path.is_empty():
		var filename := str(_project.title).validate_filename().replace(".", "_").left(72)
		if filename.is_empty():
			filename = "VFX"
		var candidate := filename
		var suffix := 1
		while FileAccess.file_exists(Data.PRESET_DIR.path_join(candidate + ".json")):
			suffix += 1
			candidate = "%s %d" % [filename, suffix]
		path = Data.PRESET_DIR.path_join(candidate + ".json")
	var result := Data.save_project(_project, path)
	if result != OK:
		_status.text = "Falha ao salvar: %s" % error_string(result)
		return
	_saved_path = path
	_save_draft()
	_rebuild_preset_menu()
	_status.text = "Preset salvo · %s" % path.get_file()


func _rebuild_preset_menu() -> void:
	var menu := _preset_button.get_popup()
	menu.clear()
	menu.add_item("Pulso prismático · demonstração", 0)
	menu.add_separator()
	var count := 0
	if not DirAccess.dir_exists_absolute(Data.PRESET_DIR):
		return
	for name in DirAccess.get_files_at(Data.PRESET_DIR):
		if name.begins_with(".") or name.get_extension() != "json":
			continue
		count += 1
		var preset := Data.load_project(Data.PRESET_DIR.path_join(name))
		menu.add_item(str(preset.get("title", name.get_basename())), count)
		menu.set_item_metadata(menu.item_count - 1, name)


func _open_preset(id: int) -> void:
	var path := ""
	var project := Data.demonstration()
	if id != 0:
		var menu := _preset_button.get_popup()
		path = Data.PRESET_DIR.path_join(str(menu.get_item_metadata(menu.get_item_index(id))))
		project = Data.load_project(path)
		if project.is_empty():
			_status.text = "Preset inválido ou de formato incompatível."
			return
	_checkpoint()
	_restore({"project": project, "selection": Vector2i(0, -1), "path": path})
	_status.text = "Preset aberto · %s" % _project.title


var _draft_timer: SceneTreeTimer


func _schedule_draft() -> void:
	if not _test_session and _draft_timer == null:
		_draft_timer = get_tree().create_timer(0.45)
		_draft_timer.timeout.connect(func():
			_draft_timer = null
			_save_draft())


func _save_draft() -> void:
	if not _test_session:
		Data.save_draft(_project, _saved_path)


func _changed() -> void:
	_sync_timing()
	_update_preview()
	_schedule_draft()


func _show_inspector() -> void:
	var scroll := _property_scroll.scroll_vertical
	_clear_properties()
	var layer := _layer()
	var group := _group()
	if layer.is_empty():
		if not group.is_empty():
			_inspector.add_child(_label(group.name, 18, TEXT))
			var field := _entry(_inspector, group.name, "Nome do grupo")
			_commit_text(field, func(value: String):
				if not value.is_empty(): group.name = value
				_sync_tree())
			_note("Adicione uma camada ao grupo ou selecione uma existente.")
		return
	var heading := _row(_inspector, 6)
	var layer_title := _label(layer.name, 18, TEXT)
	layer_title.clip_text = true
	layer_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(layer_title)
	_button(heading, "Ver", _focus_layer.bind(layer), "Ir ao meio da janela desta camada")
	if layer.locked:
		_note("Camada travada. Use Travar no painel Camadas para liberar.")
		return
	_inspector_tab = maxi(_inspector_tab, 0)
	var tabs := _row(_inspector, 3)
	for index in 5:
		var text: String = ["Forma", "Poses", "Tempo", "Mov.", "Partes"][index]
		var button := _button(tabs, text, _select_tab.bind(index), "", true)
		button.button_pressed = _inspector_tab == index
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	match _inspector_tab:
		0: _shape_controls(layer)
		1: _pose_controls(layer)
		2: _timing_controls(layer)
		3: _motion_controls(layer)
		4: _part_controls(layer)
	_property_scroll.set_deferred("scroll_vertical", scroll)


func _focus_layer(layer: Dictionary) -> void:
	var span := Data.layer_span(layer, _starts)
	_seek(lerpf(span.x, span.y, 0.48))


func _clear_properties() -> void:
	for child in _inspector.get_children():
		_inspector.remove_child(child)
		child.queue_free()


func _select_tab(tab: int) -> void:
	_inspector_tab = tab
	_property_scroll.scroll_vertical = 0
	_show_inspector()


func _shape_controls(layer: Dictionary) -> void:
	var name_field := _entry(_inspector, layer.name, "Nome da camada")
	_commit_text(name_field, func(value: String):
		if not value.is_empty(): layer.name = value
		_sync_tree()
		_show_inspector())
	var groups := []
	for group in _project.groups:
		groups.append(group.name)
	_choice(_inspector, "Grupo", groups, _selection.x, _move_to_group)
	_section("Geometria")
	var keys := Meshes.SHAPES.keys()
	var shape_index := keys.find(layer.shape)
	var shapes := _choice(_inspector, "Forma", Meshes.SHAPES.values(), shape_index, func(index: int):
		if layer.model.is_empty() and layer.shape == keys[index]:
			return
		_checkpoint()
		layer.shape = keys[index]
		layer.model = ""
		if layer.look == 3:
			layer.look = 0
		if layer.shape == "flipbook":
			if layer.texture.is_empty() and not _sheet_paths.is_empty():
				var cel_fire := "res://assets/vfx/flipbook_fire_cel.png"
				layer.texture = cel_fire if _sheet_paths.has(cel_fire) else _sheet_paths[0]
			layer.orientation = 4
			layer.forward_axis = 2
		_sync_tree()
		_show_inspector()
		_changed())
	shapes.allow_reselect = true
	var paths := _model_paths.duplicate()
	if not layer.model.is_empty() and not paths.has(layer.model):
		paths.append(layer.model)
	var names := ["Usar a forma selecionada"]
	for path in paths:
		names.append(path.get_file().get_basename().replace("_", " "))
	var row := _row(_inspector, 4)
	_choice(row, "Modelo", names, paths.find(layer.model) + 1, func(index: int):
		_choose_model(layer, "" if index == 0 else paths[index - 1]))
	_button(row, "…", _browse_model.bind(layer), "Escolher outro modelo já importado no projeto")
	if not layer.model.is_empty():
		if not ResourceLoader.exists(layer.model):
			_note("Modelo indisponível. A prévia usa a forma selecionada.")
	else:
		var geometry: Array = []
		if layer.shape in ["sphere", "capsule", "cylinder", "cone", "tube", "dome", "star", "crown", "crown3d", "torus", "arc", "crescent", "spiral", "wave", "zigzag", "slash"]:
			geometry.append(["sides", "Lados", 3, 48, 1])
		if layer.shape in ["sphere", "capsule", "box", "cylinder", "cone", "pyramid", "prism", "tube", "dome", "torus", "arc", "crescent", "spiral", "wave", "zigzag", "slash"]:
			geometry.append(["detail", "Subdivisões", 3, 28, 1])
		if layer.shape in ["dome", "tube", "crown", "crown3d", "star", "cross", "wave", "zigzag"]:
			geometry.append(["profile", "Perfil", 0.04, 0.95, 0.01])
		if layer.shape in ["arc", "crescent", "spiral", "wave", "zigzag", "slash"]:
			geometry.append(["sweep", "Abertura", 5, 1440, 1, "°"])
		if layer.shape in ["torus", "arc", "crescent", "spiral", "wave", "zigzag", "slash", "crown", "crown3d", "star", "cross", "square", "rhombus", "triangle", "pentagon", "hexagon", "octagon"]:
			geometry.append(["thickness", "Espessura", 0.02, 0.8, 0.01])
		_parameters(_inspector, layer, geometry)
	_section("Material")
	var looks: Array = Data.LOOKS.duplicate()
	if layer.model.is_empty():
		looks.pop_back()
	_choice(_inspector, "Acabamento", looks, mini(int(layer.look), looks.size() - 1), func(index: int):
		_set_choice(layer, "look", index, true))
	if layer.look == 3 and not layer.model.is_empty():
		_note("O material original mantém a textura e a cor do modelo. Escolha Cel shading ou Emissivo para editar a aparência.")
		return
	if layer.shape == "flipbook" and layer.model.is_empty():
		var textures := ["Sem textura"]
		var sheet_paths := _sheet_paths.duplicate()
		for path in sheet_paths:
			textures.append(path.get_file().get_basename())
		_choice(_inspector, "Textura", textures, sheet_paths.find(layer.texture) + 1, func(index: int):
			_set_choice(layer, "texture", "" if index == 0 else sheet_paths[index - 1]))
		_parameters(_inspector, layer, [["sheet_columns", "Colunas", 1, 16, 1], ["sheet_rows", "Linhas", 1, 16, 1]])
	_color_rows("Cor inicial", layer.color_start)
	_color_rows("Cor final", layer.color_end)
	_parameters(_inspector, layer, [
		["emission_start", "Brilho inicial", 0, 2, 0.01], ["emission_end", "Brilho final", 0, 2, 0.01],
		["opacity_start", "Opacidade inicial", 0, 1, 0.01], ["opacity_end", "Opacidade final", 0, 1, 0.01],
		["rim", "Brilho de borda", 0, 2, 0.01], ["bands", "Faixas de luz", 2, 8, 1],
		["erosion", "Erosão", 0, 1, 0.01], ["noise_scale", "Escala do ruído", 0.2, 15, 0.1]])


func _color_rows(title: String, rgb: Array) -> void:
	var row := _row(_inspector, 5)
	row.add_child(_label(title, 13, TEXT))
	_spacer(row)
	var swatch := ColorRect.new()
	swatch.custom_minimum_size = Vector2(44, 12)
	swatch.color = Data.color(rgb)
	row.add_child(swatch)
	for axis in 3:
		_slider(_inspector, ["R", "G", "B"][axis], rgb[axis], 0.0, 1.0, 0.01, func(value: float):
			rgb[axis] = value
			swatch.color = Data.color(rgb)
			_changed())


func _pose_controls(layer: Dictionary) -> void:
	if layer.look != 3 or layer.model.is_empty():
		_choice(_inspector, "Eixo da afinação", Data.AXES, layer.deform_axis, func(index: int):
			_set_choice(layer, "deform_axis", index))
	else:
		_note("A afinação de vértices está disponível com os materiais do lab.")
	for key in ["pose_start", "pose_end"]:
		var pose: Dictionary = layer[key]
		var intro := _row(_inspector, 5)
		intro.add_child(_label("Pose inicial" if key == "pose_start" else "Pose final", 15, ACCENT))
		_spacer(intro)
		_button(intro, "Copiar outra", _copy_other_pose.bind(layer, key), "Copiar todos os valores da outra pose")
		_section("Transformação")
		_vector_controls(_inspector, pose.position, "Posição", -6.0, 6.0, 0.01, " m")
		_vector_controls(_inspector, pose.rotation, "Rotação", -360.0, 360.0, 1.0, "°")
		_vector_controls(_inspector, pose.scale, "Escala", 0.01, 8.0, 0.01, "×")
		if layer.look == 3 and not layer.model.is_empty():
			continue
		_section("Afinação de vértices")
		_parameters(_inspector, pose, [
			["tip", "Afinar ponta", 0, 1, 0.01], ["tip_power", "Curva da ponta", 0.1, 4, 0.01],
			["base", "Afinar base", 0, 1, 0.01], ["bulge", "Barriga", -0.9, 2, 0.01],
			["flat", "Achatar", 0, 0.99, 0.01], ["twist", "Torção", -360, 360, 1, "°"],
			["bend", "Curvatura", -3, 3, 0.01], ["stretch", "Alongar modelo", -0.9, 3, 0.01],
			["shear", "Cisalhar", -3, 3, 0.01], ["wave", "Ondular", -0.5, 0.5, 0.01],
			["wave_frequency", "Ondas", 0.25, 12, 0.05]])


func _copy_other_pose(layer: Dictionary, key: String) -> void:
	var other := "pose_end" if key == "pose_start" else "pose_start"
	_checkpoint()
	layer[key] = layer[other].duplicate(true)
	_show_inspector()
	_changed()


func _timing_controls(layer: Dictionary) -> void:
	_section("Janela da camada")
	_choice(_inspector, "Começa em", Data.PHASES, layer.first_phase, func(index: int):
		_checkpoint()
		layer.first_phase = index
		layer.last_phase = maxi(index, layer.last_phase)
		_show_inspector()
		_changed())
	_choice(_inspector, "Termina em", Data.PHASES, layer.last_phase, func(index: int):
		_checkpoint()
		layer.last_phase = index
		layer.first_phase = mini(index, layer.first_phase)
		_show_inspector()
		_changed())
	_percentage_pair(layer, "start_pct", "end_pct", "Início da janela", "Fim da janela")
	_parameters(_inspector, layer, [["fade_in", "Entrada suave", 0, 1, 0.01], ["fade_out", "Saída suave", 0, 1, 0.01]])
	_section("Transição entre poses")
	_percentage_pair(layer, "pose_start_pct", "pose_end_pct", "Início do movimento", "Fim do movimento")
	_choice(_inspector, "Curva da pose", Data.EASES, layer.ease, func(index: int):
		_set_choice(layer, "ease", index))
	_percentage_pair(layer, "deform_start_pct", "deform_end_pct", "Início da afinação", "Fim da afinação")
	_choice(_inspector, "Curva da afinação", Data.EASES, layer.deform_ease, func(index: int):
		_set_choice(layer, "deform_ease", index))


func _motion_controls(layer: Dictionary) -> void:
	_section("Trajetória relativa")
	_choice(_inspector, "Ancorar em", Data.ANCHORS, layer.anchor, func(index: int):
		_set_choice(layer, "anchor", index, true))
	_choice(_inspector, "Orientar para", Data.ORIENTATIONS, layer.orientation, func(index: int):
		_set_choice(layer, "orientation", index, true))
	if layer.orientation != 0:
		_choice(_inspector, "Eixo que aponta", Data.AXES, layer.forward_axis, func(index: int):
			_set_choice(layer, "forward_axis", index))
	_parameters(_inspector, layer, [["height_ratio", "Altura relativa", -0.5, 2.0, 0.01, "×"]])
	if layer.anchor == 3:
		_choice(_inspector, "Caminho", Data.PATHS, layer.path, func(index: int):
			_set_choice(layer, "path", index, true))
		_parameters(_inspector, layer, [
			["travel_start", "Ponto de partida", -0.5, 1.5, 0.01], ["travel_end", "Ponto de chegada", -0.5, 1.5, 0.01]])
		if layer.path == 1:
			_vector_controls(_inspector, layer.handle_start, "Controle A", -8, 8, 0.02, " m")
			_vector_controls(_inspector, layer.handle_end, "Controle B", -8, 8, 0.02, " m")
		else:
			_parameters(_inspector, layer, [["arc_height", "Arco vertical", -4, 5, 0.01, " m"],
				["arc_side", "Arco lateral", -4, 4, 0.01, " m"]])
	_parameters(_inspector, layer, [
		["orbit_radius", "Raio da órbita", 0, 5, 0.01, " m"], ["orbit_turns", "Voltas", -6, 6, 0.05],
		["orbit_angle", "Ângulo inicial", -360, 360, 1, "°"]])
	_choice(_inspector, "Eixo da órbita", Data.AXES, layer.orbit_axis, func(index: int):
		_set_choice(layer, "orbit_axis", index))

	var header := _row(_inspector, 5)
	header.add_child(_label("Animações", 15, ACCENT))
	_spacer(header)
	var add := _button(header, "+ Animação", _add_animation.bind(layer))
	add.disabled = layer.animations.size() >= Data.MAX_ANIMATIONS
	for index in layer.animations.size():
		var animation: Dictionary = layer.animations[index]
		var card := _column(_panel(_inspector, BG, 6), 5)
		var row := _row(card, 5)
		_choice(row, "Tipo", Data.ANIMATIONS, animation.kind, func(item: int): _set_choice(animation, "kind", item, true))
		_button(row, "×", _remove_animation.bind(layer, index), "Excluir esta animação")
		if animation.kind not in [2, 7, 8, 11]:
			_choice(card, "Eixo", Data.AXES, animation.axis, func(item: int): _set_choice(animation, "axis", item))
		_choice(card, "Curva", Data.EASES, animation.ease, func(item: int): _set_choice(animation, "ease", item))
		var controls := [["amount", "Intensidade", 0 if animation.kind in [7, 8] else -6,
			1 if animation.kind in [7, 8] else 6, 0.02]]
		var supports_hold: bool = animation.kind in [1, 2, 3, 4, 9, 10, 13, 15]
		if animation.kind not in [0, 7, 8, 11, 12] and not (supports_hold and animation.hold):
			controls.append_array([["cycles", "Repetições", 0, 20, 0.1], ["ramp", "Rampa", 0, 0.5, 0.01]])
		_parameters(card, animation, controls)
		_percentage_pair(animation, "start", "end", "Início", "Fim", card)
		if supports_hold:
			_check(card, "Vai uma vez e mantém", animation.hold, func(value: bool): _set_choice(animation, "hold", value, true))


func _add_animation(layer: Dictionary) -> void:
	_checkpoint()
	layer.animations.append(Data.ANIMATION.duplicate())
	_show_inspector()
	_changed()


func _remove_animation(layer: Dictionary, index: int) -> void:
	_checkpoint()
	layer.animations.remove_at(index)
	_show_inspector()
	_changed()


func _part_controls(layer: Dictionary) -> void:
	_section("Divisão e distribuição")
	_choice(_inspector, "Distribuição", Data.PART_MODES, layer.part_mode, func(index: int):
		_set_choice(layer, "part_mode", index))
	_choice(_inspector, "Eixo radial / giro", Data.AXES, layer.part_axis, func(index: int):
		_set_choice(layer, "part_axis", index))
	_parameters(_inspector, layer, [
		["part_count", "Quantidade", 1, 24, 1], ["part_radius", "Separação inicial", 0, 4, 0.01, " m"],
		["part_end_radius", "Separação final", 0, 5, 0.01, " m"], ["part_stagger", "Atraso entre partes", 0, 0.95, 0.01],
		["part_rotation", "Rotação", -720, 720, 1, "°"], ["part_size", "Tamanho", 0.05, 3, 0.01, "×"],
		["part_variation", "Variação", 0, 0.95, 0.01], ["part_lift", "Elevação", -3, 5, 0.01, " m"]])
	_percentage_pair(layer, "part_start_pct", "part_end_pct", "Início da separação", "Fim da separação")
	_choice(_inspector, "Curva da separação", Data.EASES, layer.part_ease, func(index: int):
		_set_choice(layer, "part_ease", index))
	_section("Rastro temporal")
	_parameters(_inspector, layer, [
		["trail_count", "Amostras", 0, 14, 1], ["trail_time", "Duração", 0.02, 1.2, 0.01, " s"],
		["trail_opacity", "Opacidade", 0, 1, 0.01], ["trail_scale", "Escala da cauda", 0.02, 2.0, 0.01, "×"]])


func _show_phase_settings() -> void:
	_clear_properties()
	_inspector_tab = -1
	_inspector.add_child(_label("Duração das fases", 18, TEXT))
	_note("Use 0 s para pular uma fase. O relógio pertence à prévia do laboratório.")
	for index in Data.PHASES.size():
		_slider(_inspector, Data.PHASES[index], _project.phases[index], 0.0, 5.0, 0.005, func(value: float):
			_project.phases[index] = value
			_changed(), " s")
	_section("Variações determinísticas")
	_slider(_inspector, "Semente", _project.seed, 0, 999999, 1, func(value: float):
		_project.seed = int(value)
		_changed())


var _background := 0
var _grid_visible := true
var _actors_visible := true
const STAGE_BACKGROUNDS := [Color("#141d29"), Color("#31353c"), Color("#111318"), Color("#c4ccd0")]


func _show_stage_settings() -> void:
	_clear_properties()
	_inspector_tab = -2
	_inspector.add_child(_label("Palco de prévia", 18, TEXT))
	_section("Câmera")
	_view_slider(_camera_values, "yaw", "Giro horizontal", -180, 180, 1, _update_camera, "°")
	_view_slider(_camera_values, "pitch", "Inclinação", 1, 88, 1, _update_camera, "°")
	_view_slider(_camera_values, "zoom", "Distância da câmera", 2, 20, 0.05, _update_camera, " m")
	_section("Atacante e alvo")
	_view_slider(_rig_values, "distance", "Distância entre atores", 1, 14, 0.05, _update_rig, " m")
	_view_slider(_rig_values, "attacker", "Altura do atacante", 0.3, 4, 0.02, _update_rig, " m")
	_view_slider(_rig_values, "target", "Altura do alvo", 0.3, 4, 0.02, _update_rig, " m")
	_section("Ambiente")
	_choice(_inspector, "Fundo", ["Ardósia", "Cinza", "Escuro", "Claro"], _background, func(index: int):
		_background = index
		_update_environment())
	_check(_inspector, "Mostrar grade", _grid_visible, func(value: bool):
		_grid_visible = value
		_update_environment())
	_check(_inspector, "Mostrar manequins", _actors_visible, func(value: bool):
		_actors_visible = value
		_update_environment())


func _update_environment() -> void:
	_stage.environment_view(STAGE_BACKGROUNDS[_background], _grid_visible, _actors_visible)
	_position_markers()


func _view_slider(data: Dictionary, key: String, title: String, minimum: float, maximum: float, step: float, update: Callable, unit: String) -> void:
	_slider(_inspector, title, data[key], minimum, maximum, step, func(value: float):
		data[key] = value
		update.call(), unit, false)


func _browse_model(layer: Dictionary) -> void:
	_picker_layer = layer
	_model_dialog.current_dir = "res://assets/vfx"
	_model_dialog.popup_centered_ratio(0.64)


func _on_model_file(path: String) -> void:
	if not path.get_extension().to_lower() in MODEL_EXTENSIONS or _layer() != _picker_layer:
		return
	_choose_model(_picker_layer, path)
	_picker_layer = {}


func _choose_model(layer: Dictionary, path: String) -> void:
	if not path.is_empty() and Meshes.model_pieces(path).is_empty():
		_status.text = "Nenhuma malha estática encontrada em %s." % path.get_file()
		_show_inspector()
		return
	_checkpoint()
	layer.model = path
	if path.is_empty() and layer.look == 3:
		layer.look = 0
	_sync_tree()
	_show_inspector()
	_changed()


func _set_choice(data: Dictionary, key: String, value: Variant, reload := false) -> void:
	if data[key] == value:
		return
	_checkpoint()
	data[key] = value
	if reload:
		_show_inspector()
	_changed()


func _vector_controls(parent: VBoxContainer, values: Array, title: String, minimum: float, maximum: float, step: float, unit: String) -> void:
	for axis in 3:
		_slider(parent, "%s %s" % [title, "XYZ"[axis]], values[axis], minimum, maximum, step, func(value: float):
			values[axis] = value
			_changed(), unit)


func _parameters(parent: VBoxContainer, data: Dictionary, specs: Array) -> void:
	for spec in specs:
		var key: String = spec[0]
		var integer := data[key] is int
		var slider := _slider(parent, spec[1], float(data[key]), spec[2], spec[3], spec[4], func(value: float):
			data[key] = int(value) if integer else value
			_changed(), spec[5] if spec.size() > 5 else "")
		slider.set_meta("property", key)


func _percentage_pair(data: Dictionary, start: String, end: String, start_label: String, end_label: String, parent: VBoxContainer = null) -> void:
	var container := _inspector if parent == null else parent
	var low := _slider(container, start_label, float(data[start]) * 100.0, 0, 100, 1, Callable(), "%")
	var high := _slider(container, end_label, float(data[end]) * 100.0, 0, 100, 1, Callable(), "%")
	low.value_changed.connect(func(value: float):
		data[start] = value / 100.0
		if data[start] > data[end]:
			data[end] = value / 100.0
			_set_slider_value(high, value)
		_changed())
	high.value_changed.connect(func(value: float):
		data[end] = value / 100.0
		if data[end] < data[start]:
			data[start] = value / 100.0
			_set_slider_value(low, value)
		_changed())


func _slider(parent: Container, title: String, value: float, minimum: float, maximum: float, step: float,
		update: Callable, unit := "", undoable := true) -> HSlider:
	var row := _row(parent, 5)
	var label := _label(title, 12, MUTED)
	label.clip_text = true
	label.custom_minimum_size.x = 135 if parent == _inspector else 84
	label.tooltip_text = title
	row.add_child(label)
	var slider := HSlider.new()
	slider.min_value = minimum
	slider.max_value = maximum
	slider.step = step
	slider.value = value
	slider.tooltip_text = title
	slider.custom_minimum_size.x = 47
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(slider)
	var fmt := "%d%s" if step >= 1.0 else ("%.3f%s" if step < 0.01 else "%.2f%s")
	var digits := _label(fmt % [slider.value, unit], 12, TEXT)
	digits.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	digits.custom_minimum_size.x = 60 if maximum >= 9999 else 45
	row.add_child(digits)
	slider.value_changed.connect(func(next: float): digits.text = fmt % [next, unit])
	slider.set_meta("digits", digits)
	slider.set_meta("format", fmt)
	slider.set_meta("unit", unit)
	if undoable:
		var dragging := [false]
		var recorded := [false]
		slider.drag_started.connect(func():
			dragging[0] = true
			recorded[0] = false)
		slider.drag_ended.connect(func(_changed_value: bool): dragging[0] = false)
		slider.value_changed.connect(func(_unused: float):
			if not dragging[0] or not recorded[0]:
				_checkpoint()
				recorded[0] = true)
	if update.is_valid():
		slider.value_changed.connect(update)
	return slider



func _set_slider_value(control: HSlider, value: float) -> void:
	control.set_value_no_signal(value)
	var digits := control.get_meta("digits") as Label
	digits.text = str(control.get_meta("format")) % [control.value, control.get_meta("unit")]


func _choice(parent: Container, title: String, values: Array, index: int, callback: Callable) -> OptionButton:
	var row := _row(parent, 5)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var label := _label(title, 12, MUTED)
	label.custom_minimum_size.x = 110 if parent == _inspector else 51
	label.clip_text = true
	label.tooltip_text = title
	row.add_child(label)
	var control := OptionButton.new()
	control.fit_to_longest_item = false
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	control.clip_text = true
	control.custom_minimum_size.x = 38
	for item in values:
		control.add_item(str(item))
	control.select(index)
	row.add_child(control)
	control.item_selected.connect(callback)
	return control


func _section(text: String) -> void:
	var label := _label(text, 14, ACCENT)
	_inspector.add_child(label)


func _note(text: String) -> void:
	var label := _label(text, 13, MUTED)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_inspector.add_child(label)


func _commit_text(field: LineEdit, update: Callable) -> void:
	var saved := [field.text]
	var commit := func():
		var value := field.text.strip_edges()
		if value == saved[0]:
			return
		saved[0] = value
		_checkpoint()
		update.call(value)
		_changed()
	field.focus_entered.connect(func(): saved[0] = field.text)
	field.focus_exited.connect(commit)
	field.text_submitted.connect(func(_text: String):
		commit.call()
		field.release_focus())


func _entry(parent: Container, text: String, placeholder: String) -> LineEdit:
	var edit := LineEdit.new()
	edit.text = text
	edit.placeholder_text = placeholder
	edit.max_length = 72
	parent.add_child(edit)
	return edit


func _check(parent: Container, text: String, value: bool, callback: Callable) -> void:
	var control := CheckButton.new()
	control.text = text
	control.button_pressed = value
	parent.add_child(control)
	control.toggled.connect(callback)


func _panel(parent: Container, color: Color, padding: int, expand := false) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _box(color, LINE if color != BG else BG, padding))
	if expand:
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(panel)
	return panel


func _row(parent: Container, gap: int) -> HBoxContainer:
	var result := HBoxContainer.new()
	result.add_theme_constant_override("separation", gap)
	parent.add_child(result)
	return result


func _column(parent: Container, gap: int) -> VBoxContainer:
	var result := VBoxContainer.new()
	result.add_theme_constant_override("separation", gap)
	parent.add_child(result)
	return result


func _spacer(parent: Container) -> void:
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(spacer)


func _label(text: String, font_size: int, color: Color) -> Label:
	var result := Label.new()
	result.text = text
	result.add_theme_font_size_override("font_size", font_size)
	result.add_theme_color_override("font_color", color)
	return result


func _button(parent: Container, text: String, callback: Callable, tooltip := "", toggles := false) -> Button:
	var button := Button.new()
	button.text = text
	button.tooltip_text = tooltip
	button.toggle_mode = toggles
	button.pressed.connect(callback)
	parent.add_child(button)
	return button


func _box(background: Color, border: Color, padding: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = background
	box.border_color = border
	box.set_border_width_all(1)
	box.set_corner_radius_all(4)
	box.content_margin_left = padding
	box.content_margin_right = padding
	box.content_margin_top = padding
	box.content_margin_bottom = padding
	return box


func _make_theme() -> Theme:
	var skin := Theme.new()
	skin.default_font_size = FONT_SIZE
	skin.set_color("font_color", "Label", TEXT)
	for type in ["Button", "OptionButton", "MenuButton"]:
		skin.set_color("font_color", type, TEXT)
		skin.set_color("font_hover_color", type, TEXT)
		skin.set_color("font_pressed_color", type, ACCENT)
		skin.set_color("font_disabled_color", type, Color("#607080"))
		skin.set_stylebox("normal", type, _box(Color("#213142"), LINE, 4))
		skin.set_stylebox("hover", type, _box(Color("#2a4052"), ACCENT.darkened(0.4), 4))
		skin.set_stylebox("pressed", type, _box(Color("#2b4355"), ACCENT.darkened(0.35), 4))
		skin.set_stylebox("disabled", type, _box(Color("#1c2733"), LINE.darkened(0.2), 4))
	skin.set_stylebox("panel", "Tree", _box(Color("#111a24"), LINE, 4))
	skin.set_stylebox("selected_focus", "Tree", _box(Color("#2a4255"), Color("#46738d"), 4))
	skin.set_stylebox("selected", "Tree", _box(Color("#273b4b"), LINE, 4))
	skin.set_constant("v_separation", "Tree", 7)
	skin.set_stylebox("normal", "LineEdit", _box(Color("#131d28"), LINE, 5))
	skin.set_color("font_color", "LineEdit", TEXT)
	skin.set_stylebox("panel", "PopupMenu", _box(Color("#182330"), LINE, 6))
	skin.set_stylebox("hover", "PopupMenu", _box(Color("#2e495b"), LINE, 3))
	skin.set_color("font_color", "PopupMenu", TEXT)
	skin.set_stylebox("slider", "HSlider", _box(Color("#354353"), Color("#354353"), 2))
	skin.set_stylebox("grabber_area", "HSlider", _box(Color("#5c97a8"), Color("#5c97a8"), 2))
	skin.set_stylebox("grabber_area_highlight", "HSlider", _box(ACCENT, ACCENT, 2))
	return skin


func _emphasize(button: Button) -> void:
	button.add_theme_stylebox_override("normal", _box(ACCENT, ACCENT, 4))
	button.add_theme_color_override("font_color", Color("#102532"))
	button.add_theme_color_override("font_hover_color", Color.WHITE)

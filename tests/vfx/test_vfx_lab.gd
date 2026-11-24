extends SceneTree
## godot --headless --path . --script res://tests/vfx/test_vfx_lab.gd -- --test-vfx-lab

const LAB = preload("res://scenes/debug/vfx_lab.tscn")
const Data = preload("res://scripts/debug/vfx_lab/lab_data.gd")
const Meshes = preload("res://scripts/debug/vfx_lab/lab_meshes.gd")
var _checks := 0
var _failures := 0
var _lab: Control


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_lab = LAB.instantiate()
	root.add_child(_lab)
	_lab._test_session = true
	_lab._restore({"project": Data.demonstration(), "selection": Vector2i(1, 0), "path": ""})
	await process_frame

	var fixture := Data.demonstration()
	var starts := Data.phase_starts(fixture.phases)
	var shot: Dictionary = fixture.groups[1].layers[0]
	var span := Data.layer_span(shot, starts)
	_expect(is_equal_approx(span.y, starts[6]), "O núcleo chega no começo do impacto")
	_expect(_lab._stage.active_count() > 0, "Prévia tem geometria no instante da demonstração")

	_test_shapes()
	_test_models()
	_test_spatial_sampling(fixture, shot, starts)
	_test_layers()
	_test_controls()
	_test_save_buttons()
	_lab._restore({"project": fixture, "selection": Vector2i(1, 0), "path": ""})
	_test_transport(starts)
	await _capture_requested(starts)
	print("VFX_LAB_JSON: ", JSON.stringify({"checks": _checks, "failures": _failures,
		"shapes": Meshes.SHAPES.size(), "models": _lab._model_paths.size(), "views": ["normal", "mirror"]}))
	_lab.queue_free()
	await process_frame
	quit(0 if _failures == 0 else 1)


func _test_shapes() -> void:
	for kind in Meshes.SHAPES:
		var layer := Data.new_layer(kind)
		var mesh := Meshes.build(layer)[0].mesh as Mesh
		_expect(mesh.get_surface_count() > 0 and mesh.get_aabb().size.length() > 0.1, "Forma gerada: " + kind)


func _test_models() -> void:
	var paths: PackedStringArray = _lab._model_paths
	_expect(paths.size() >= 10, "Catálogo contém os modelos de VFX do Crawlmon")
	for path in paths:
		var pieces := Meshes.model_pieces(path)
		_expect(not pieces.is_empty(), "Modelo com geometria estática: " + path.get_file())
		if not pieces.is_empty():
			var bounds: AABB = pieces[0].mesh.get_aabb()
			_expect(bounds.get_center().is_equal_approx(Vector3.ZERO), "Modelo centralizado: " + path.get_file())
			_expect(is_equal_approx(bounds.size[bounds.size.max_axis_index()], 1.0), "Modelo normalizado: " + path.get_file())
	var button := _option("Modelo")
	_expect(button != null and button.item_count > 1, "Modelos selecionáveis no painel")
	if button != null and button.item_count > 1:
		button.select(1)
		button.item_selected.emit(1)
		_expect(_lab._layer().model == paths[0], "Seletor trocou a forma pelo modelo")
		_expect(_lab._stage.active_count() > 0, "A prévia aceita o modelo importado")
		var shapes := _option("Forma")
		shapes.select(Meshes.SHAPES.keys().find("crown3d"))
		shapes.item_selected.emit(shapes.selected)
		_expect(_lab._layer().shape == "crown3d" and _lab._layer().model.is_empty(), "Coroa por clique substitui o modelo")


func _test_spatial_sampling(fixture: Dictionary, shot: Dictionary, starts: PackedFloat32Array) -> void:
	var stage: Node3D = _lab._stage
	var rig_cases := [[1.60, 2.0, 6.8], [1.10, 3.12, 9.4], [2.40, 0.85, 3.7]]
	var curved := shot.duplicate(true)
	curved.path = 1
	curved.handle_start = [0.2, 0.35, -1.2]
	curved.handle_end = [1.4, -0.7, 2.0]
	var times := [0.0, 0.18, 0.52, 0.84, 1.0]
	for layer in [shot, curved]:
		for rig in rig_cases:
			stage.configure(false, rig[2], rig[0], rig[1])
			var samples: Array[Vector3] = []
			for u in times:
				samples.append((stage.pose_at(layer, u, 0, 235).transform as Transform3D).origin)
			stage.configure(true, rig[2], rig[0], rig[1])
			for index in samples.size():
				var mirrored: Vector3 = (stage.pose_at(layer, times[index], 0, 235).transform as Transform3D).origin
				_expect(mirrored.is_equal_approx(samples[index] * Vector3(-1.0, 1.0, -1.0)),
					"Arco e Bézier espelhados com alturas e distâncias diferentes")
	stage.configure(false, 6.8, 1.60, 2.0)
	var spark: Dictionary = fixture.groups[2].layers[1]
	var a: Dictionary = stage.pose_at(spark, 0.65, 4, 235)
	var b: Dictionary = stage.pose_at(spark, 0.65, 4, 235)
	var c: Dictionary = stage.pose_at(spark, 0.65, 4, 236)
	_expect(a.transform == b.transform and a.alpha == b.alpha, "Scrub no mesmo instante é determinístico")
	_expect(a.transform != c.transform, "Semente muda a posição do fragmento")
	_expect(stage.pose_at(spark, 1.0, 2, 235).alpha == 0.0, "Estilhaços dissipam por completo")
	stage.present(fixture, starts, starts[-1], Vector2i(-1, -1))
	_expect(stage.active_count() == 0, "Nenhum nó de efeito visível após o fim")


func _test_layers() -> void:
	var initial: int = _lab._count_layers()
	_button("+ Grupo").pressed.emit()
	var group_index: int = _lab._selection.x
	_button("+ Camada").pressed.emit()
	_expect(_lab._count_layers() == initial + 1 and _lab._selection == Vector2i(group_index, 0), "Clique cria grupo e camada")
	_button("Duplicar").pressed.emit()
	_expect(_lab._group().layers.size() == 2, "Camada duplicada")
	_button("↑").pressed.emit()
	_expect(_lab._selection.y == 0, "Ordem de camadas alterada")
	_button("Solo").pressed.emit()
	_expect(_lab._solo == _lab._selection and _lab._stage.active_count() == 1, "Solo isola a camada ativa")
	_button("Visível").pressed.emit()
	_expect(not _lab._layer().enabled and _lab._stage.active_count() == 0, "Ocultar muda a prévia")
	_button("↶").pressed.emit()
	_expect(_lab._layer().enabled, "Undo restaura a visibilidade")
	_button("↷").pressed.emit()
	_expect(not _lab._layer().enabled, "Redo reaplica a visibilidade")
	_button("Visível").pressed.emit()
	_button("Travar").pressed.emit()
	var count_before_delete: int = _lab._count_layers()
	_button("Excluir").pressed.emit()
	_expect(_lab._count_layers() == count_before_delete, "Travar protege contra exclusão")
	_button("Travar").pressed.emit()
	var destination := _option("Grupo")
	destination.select(0)
	destination.item_selected.emit(0)
	_expect(_lab._selection.x == 0 and _lab._project.groups[group_index].layers.size() == 1, "Selecionar outro grupo transfere a camada")
	_button("Excluir").pressed.emit()
	_expect(_lab._count_layers() == initial + 1, "Camada removida no grupo de destino")


func _test_controls() -> void:
	_lab._restore({"project": Data.demonstration(), "selection": Vector2i(1, 0), "path": ""})
	_button("Partes").pressed.emit()
	var parts := _slider_with("part_count")
	var history_before: int = _lab._history.size()
	parts.drag_started.emit()
	parts.value = 3
	parts.value = 7
	parts.drag_ended.emit(true)
	_expect(_lab._layer().part_count == 7, "Slider modifica o número de partes")
	_expect(_lab._history.size() == mini(history_before + 1, _lab.HISTORY_LIMIT), "Um arraste cria só uma entrada de Undo")
	_button("↶").pressed.emit()
	_expect(_lab._layer().part_count == 1, "Undo volta ao valor anterior ao arraste")
	_button("↷").pressed.emit()
	_expect(_lab._layer().part_count == 7, "Redo recupera o valor final")
	_button("Mov.").pressed.emit()
	var paths := _option("Caminho")
	paths.select(1)
	paths.item_selected.emit(1)
	_expect(_lab._layer().path == 1, "Alternar para a trajetória Bézier")
	_button("+ Animação").pressed.emit()
	_button("+ Animação").pressed.emit()
	_expect(_lab._layer().animations.size() == 2, "Uma camada aceita blocos de animação em sequência")
	_button("Tempo").pressed.emit()
	var ending := _option("Termina em")
	ending.select(1)
	ending.item_selected.emit(1)
	_expect(_lab._layer().first_phase == 1 and _lab._layer().last_phase == 1, "Janela por fases mantém os limites ordenados")


func _test_save_buttons() -> void:
	var title := "vfx_lab_teste_%s_%s" % [Time.get_unix_time_from_system(), Time.get_ticks_usec()]
	_lab._header_title.text = title
	_button("Salvar preset").pressed.emit()
	var saved_path: String = _lab._saved_path
	var saved := Data.load_project(saved_path)
	_expect(not saved.is_empty() and saved == _lab._project, "Preset preserva todas as camadas e parâmetros")
	_lab._new_project()
	var menu: PopupMenu = _lab._preset_button.get_popup()
	for index in menu.item_count:
		if menu.get_item_text(index) == title:
			menu.id_pressed.emit(menu.get_item_id(index))
			break
	_expect(_lab._project == saved, "Menu reabre o preset gravado")
	_expect(Data.normalize_project({"groups": [], "phases": []}).is_empty(), "Preset inválido é rejeitado")
	if not saved_path.is_empty():
		DirAccess.remove_absolute(saved_path)


func _test_transport(starts: PackedFloat32Array) -> void:
	_lab._seek(starts[3])
	var rest: float = _lab._time
	_button("+1 q").pressed.emit()
	_expect(is_equal_approx(_lab._time, rest + 1.0 / 60.0), "Transporte avança um quadro")
	_button("Reproduzir").pressed.emit()
	_lab._process(0.10)
	_expect(_lab._time > rest + 1.0 / 60.0, "Reprodução avança o relógio")
	_button("Pausar").pressed.emit()
	_button("Espelhar").pressed.emit()
	_expect(_lab._mirrored and _lab._view_status.text.ends_with("Espelhada"), "Espelhamento pelo botão")
	_button("Espelhar").pressed.emit()


func _capture_requested(starts: PackedFloat32Array) -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):
			var directory := arg.trim_prefix("--capture-dir=")
			if DisplayServer.get_name() == "headless":
				_expect(false, "Capturas exigem o renderer gráfico")
				return
			DirAccess.make_dir_recursive_absolute(directory)
			_lab._select_tab(0)
			_lab._status.text = "Prévia independente · efeitos de exemplo editáveis"
			for view in ["normal", "mirror"]:
				for frame in [["windup", starts[1] + 0.16], ["travel", starts[3] + 0.29],
						["impact", starts[6] + 0.13], ["end", starts[-1]]]:
					_lab._seek(frame[1])
					await RenderingServer.frame_post_draw
					await RenderingServer.frame_post_draw
					var image := root.get_texture().get_image()
					var path := directory.path_join("%s_%s.png" % [view, frame[0]])
					_expect(image.save_png(path) == OK, "Captura: " + path.get_file())
				_lab._set_mirror()


func _button(caption: String) -> Button:
	return _button_below(_lab, caption)


func _button_below(node: Node, caption: String) -> Button:
	if node is Button and node.text == caption:
		return node
	for child in node.get_children():
		var result := _button_below(child, caption)
		if result != null:
			return result
	return null


func _option(caption: String) -> OptionButton:
	for node in _lab._inspector.find_children("*", "OptionButton", true, false):
		var label := node.get_parent().get_child(0) as Label
		if label != null and label.text == caption:
			return node
	return null


func _slider_with(property: String) -> HSlider:
	for node in _lab._inspector.find_children("*", "HSlider", true, false):
		if node.has_meta("property") and node.get_meta("property") == property:
			return node
	return null


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(label)

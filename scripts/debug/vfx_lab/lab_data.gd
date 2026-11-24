extends RefCounted

const PHASES := ["Start", "Wind-up", "Release", "Trajeto", "Prelúdio", "Golpe", "Impacto", "Pós-impacto", "Retorno"]
const DEFAULT_TIMES := [0.15, 0.40, 0.12, 0.30, 0.25, 0.15, 0.26, 0.20, 0.40]
const PHASE_COLORS := [Color("#8fa3b8"), Color("#f0c57e"), Color("#ff746c"), Color("#63d9ec"), Color("#ffa94d"), Color("#b79cff"), Color("#d6fa66"), Color("#7fd18b"), Color("#c9b8a0")]
const EASES := ["Linear", "Suave", "Acelera", "Desacelera", "Acelera e desacelera", "Recuo", "Quica"]
const AXES := ["X · frente", "Y · acima", "Z · lateral"]
const ANCHORS := ["Atacante", "Alvo", "Entre os dois", "Atacante → alvo"]
const PATHS := ["Arco", "Bézier 3D"]
const ORIENTATIONS := ["Eixo do Move", "Tangente", "Para o atacante", "Para o alvo", "Para a câmera"]
const PART_MODES := ["Radial", "Paralelas X", "Paralelas Y", "Paralelas Z", "Fragmentos"]
const LOOKS := ["Cel shading", "Emissivo", "Silhueta", "Material do modelo"]
const ANIMATIONS := ["Giro", "Balanço", "Pulso", "Quicar", "Flutuar", "Tremer", "Órbita", "Surgir", "Sumir", "Esticar", "Esmagar", "Crescer", "Deslizar", "Balanço lateral", "Espiral", "Inclinar", "Vibrar rotação"]
const POSE := {
	"position": [0.0, 0.0, 0.0], "rotation": [0.0, 0.0, 0.0], "scale": [0.72, 0.72, 0.72],
	"tip": 0.0, "tip_power": 1.0, "base": 0.0, "bulge": 0.0, "flat": 0.0,
	"twist": 0.0, "bend": 0.0, "stretch": 0.0, "shear": 0.0, "wave": 0.0, "wave_frequency": 2.0,
}
const LAYER := {
	"shape": "sphere", "model": "", "texture": "", "sheet_columns": 4, "sheet_rows": 4,
	"look": 0, "sides": 24, "detail": 12, "profile": 0.4, "sweep": 230.0, "thickness": 0.22,
	"color_start": [0.29, 0.91, 1.0], "color_end": [0.69, 0.34, 1.0],
	"emission_start": 0.25, "emission_end": 0.05, "opacity_start": 1.0, "opacity_end": 0.72,
	"rim": 0.2, "bands": 3, "erosion": 0.0, "noise_scale": 3.0,
	"first_phase": 3, "last_phase": 3, "start_pct": 0.0, "end_pct": 1.0,
	"pose_start_pct": 0.0, "pose_end_pct": 1.0, "deform_start_pct": 0.0, "deform_end_pct": 1.0,
	"fade_in": 0.12, "fade_out": 0.20, "ease": 1, "deform_ease": 1,
	"anchor": 3, "orientation": 0, "forward_axis": 0, "deform_axis": 1,
	"height_ratio": 0.65, "travel_start": 0.0, "travel_end": 1.0,
	"path": 0, "handle_start": [0.0, 0.8, 0.0], "handle_end": [0.0, 0.8, 0.0],
	"arc_height": 0.30, "arc_side": 0.0, "orbit_radius": 0.0, "orbit_turns": 1.0, "orbit_angle": 0.0, "orbit_axis": 0,
	"part_count": 1, "part_mode": 0, "part_radius": 0.0, "part_end_radius": 0.0, "part_stagger": 0.0,
	"part_rotation": 0.0, "part_size": 1.0, "part_variation": 0.0, "part_lift": 0.0,
	"part_start_pct": 0.0, "part_end_pct": 1.0, "part_ease": 1, "part_axis": 1,
	"trail_count": 0, "trail_time": 0.23, "trail_opacity": 0.48, "trail_scale": 0.40,
	"enabled": true, "locked": false, "animations": [],
}
const ANIMATION := {"kind": 0, "axis": 0, "amount": 0.4, "cycles": 1.0, "start": 0.0,
	"end": 1.0, "ease": 0, "hold": false, "ramp": 0.0}
const MAX_GROUPS := 32
const MAX_LAYERS := 40
const MAX_ANIMATIONS := 12
const PRESET_DIR := "user://vfx_lab"
const PRESET_VERSION := 1


static func new_project(title := "Novo VFX") -> Dictionary:
	return {"title": title, "phases": DEFAULT_TIMES.duplicate(), "seed": 235,
		"groups": [{"name": "VFX", "enabled": true, "layers": []}]}


static func new_layer(kind := "sphere") -> Dictionary:
	var layer := LAYER.duplicate(true)
	layer.merge({"name": "Nova camada", "shape": kind, "pose_start": POSE.duplicate(true),
		"pose_end": POSE.duplicate(true)}, true)
	return layer


static func demonstration() -> Dictionary:
	var project := new_project("Pulso prismático")
	var charge := new_layer("torus")
	charge.merge({"name": "Anéis de carga", "first_phase": 1, "last_phase": 2, "anchor": 0,
		"part_count": 3, "part_mode": 1, "part_radius": 0.18, "part_end_radius": 0.46, "fade_out": 0.32,
		"color_start": [0.07, 0.77, 1.0], "color_end": [0.51, 0.92, 1.0]}, true)
	charge.pose_start.scale = [0.24, 0.24, 0.24]
	charge.pose_start.rotation = [0.0, 0.0, 90.0]
	charge.pose_end.scale = [0.69, 0.69, 0.69]
	charge.pose_end.rotation = [0.0, 0.0, 90.0]
	var bolt := new_layer("capsule")
	bolt.merge({"name": "Núcleo em voo", "first_phase": 2, "last_phase": 5, "start_pct": 0.15, "end_pct": 1.0,
		"arc_height": 0.45, "arc_side": 0.35, "orientation": 1, "look": 1, "fade_in": 0.10,
		"trail_count": 12, "trail_opacity": 0.78, "trail_time": 0.36, "trail_scale": 0.38}, true)
	bolt.pose_start.scale = [0.38, 0.81, 0.38]
	bolt.pose_start.rotation = [0.0, 0.0, 90.0]
	bolt.pose_end = bolt.pose_start.duplicate(true)
	bolt.pose_end.scale = [0.47, 1.18, 0.47]
	var ring := new_layer("torus")
	ring.merge({"name": "Onda de impacto", "first_phase": 6, "last_phase": 7, "anchor": 1,
		"height_ratio": 0.12, "color_start": [0.60, 0.94, 1.0], "color_end": [0.39, 0.32, 1.0],
		"fade_in": 0.05, "fade_out": 0.72, "thickness": 0.31}, true)
	ring.pose_start.scale = [0.25, 0.12, 0.25]
	ring.pose_end.scale = [3.4, 0.55, 3.4]
	var shards := new_layer("diamond")
	shards.merge({"name": "Estilhaços", "first_phase": 6, "last_phase": 7, "anchor": 1, "look": 1,
		"part_count": 14, "part_mode": 4, "part_radius": 0.08, "part_end_radius": 2.15,
		"part_lift": 1.15, "part_rotation": 170.0, "part_variation": 0.5,
		"color_start": [0.68, 0.92, 1.0], "color_end": [0.56, 0.29, 1.0], "fade_out": 0.71}, true)
	shards.pose_start.scale = [0.13, 0.36, 0.11]
	shards.pose_end.scale = [0.04, 0.12, 0.04]
	project.groups = [
		{"name": "Preparação", "enabled": true, "layers": [charge]},
		{"name": "Projétil", "enabled": true, "layers": [bolt]},
		{"name": "Impacto", "enabled": true, "layers": [ring, shards]},
	]
	return project


static func phase_starts(phases: Array) -> PackedFloat32Array:
	var starts := PackedFloat32Array([0.0])
	for duration in phases:
		starts.append(starts[-1] + float(duration))
	return starts


static func layer_span(layer: Dictionary, starts: PackedFloat32Array) -> Vector2:
	var start := starts[int(layer.first_phase)]
	var stop := starts[int(layer.last_phase) + 1]
	return Vector2(lerpf(start, stop, float(layer.start_pct)), lerpf(start, stop, float(layer.end_pct)))


static func ease_value(value: float, curve: int) -> float:
	match curve:
		1: return value * value * (3.0 - 2.0 * value)
		2: return value * value
		3: return 1.0 - (1.0 - value) * (1.0 - value)
		4: return 2.0 * value * value if value < 0.5 else 1.0 - pow(-2.0 * value + 2.0, 2.0) / 2.0
		5: return 1.0 + 2.70158 * pow(value - 1.0, 3.0) + 1.70158 * pow(value - 1.0, 2.0)
		6:
			if value < 1.0 / 2.75: return 7.5625 * value * value
			if value < 2.0 / 2.75: return 7.5625 * pow(value - 1.5 / 2.75, 2.0) + 0.75
			if value < 2.5 / 2.75: return 7.5625 * pow(value - 2.25 / 2.75, 2.0) + 0.9375
			return 7.5625 * pow(value - 2.625 / 2.75, 2.0) + 0.984375
	return value


static func vec(values: Array) -> Vector3:
	return Vector3(values[0], values[1], values[2])


static func color(values: Array) -> Color:
	return Color(values[0], values[1], values[2])


static func interval(value: float, start: float, end: float) -> float:
	return clampf((value - start) / maxf(end - start, 0.0001), 0.0, 1.0)


static func save_project(project: Dictionary, path: String) -> Error:
	var err := DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if err != OK:
		return err
	var file := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify({"format": "crawlmon_vfx_lab", "version": PRESET_VERSION, "project": project}, "\t"))
	err = file.get_error()
	file.close()
	if err != OK:
		return err
	return DirAccess.rename_absolute(path + ".tmp", path)


static func load_project(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > 4 * 1024 * 1024:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if not parsed is Dictionary or parsed.get("format") != "crawlmon_vfx_lab" or parsed.get("version") != PRESET_VERSION:
		return {}
	return normalize_project(parsed.get("project"))


static func normalize_project(raw: Variant) -> Dictionary:
	if not raw is Dictionary or not raw.get("groups") is Array or not raw.get("phases") is Array:
		return {}
	if raw.phases.size() != PHASES.size() or raw.groups.is_empty() or raw.groups.size() > MAX_GROUPS:
		return {}
	var project := new_project(str(raw.get("title", "Novo VFX")).left(72))
	project.seed = int(_number(raw.get("seed"), 235, 0, 999999))
	for index in PHASES.size():
		project.phases[index] = _number(raw.phases[index], DEFAULT_TIMES[index], 0.0, 5.0)
	project.groups.clear()
	var total := 0
	for raw_group in raw.groups:
		if not raw_group is Dictionary or not raw_group.get("layers") is Array:
			return {}
		total += raw_group.layers.size()
		if total > MAX_LAYERS:
			return {}
		var group := {"name": str(raw_group.get("name", "VFX")).left(72),
			"enabled": raw_group.get("enabled", true) == true, "layers": []}
		for raw_layer in raw_group.layers:
			if not raw_layer is Dictionary:
				return {}
			group.layers.append(_normalize_layer(raw_layer))
		project.groups.append(group)
	return project


static func _normalize_layer(raw: Dictionary) -> Dictionary:
	var layer := _normalize_fields(new_layer(), raw)
	layer.pose_start = _normalize_fields(POSE.duplicate(true), raw.get("pose_start"))
	layer.pose_end = _normalize_fields(POSE.duplicate(true), raw.get("pose_end"))
	for key in ["pose_start", "pose_end"]:
		for axis in 3:
			layer[key].scale[axis] = clampf(layer[key].scale[axis], 0.01, 8.0)
	var animations: Variant = raw.get("animations")
	layer.animations = []
	if animations is Array:
		for entry in animations.slice(0, MAX_ANIMATIONS):
			var animation := _normalize_fields(ANIMATION.duplicate(), entry)
			animation.kind = clampi(animation.kind, 0, ANIMATIONS.size() - 1)
			animation.axis = clampi(animation.axis, 0, 2)
			animation.ease = clampi(animation.ease, 0, EASES.size() - 1)
			animation.start = clampf(animation.start, 0.0, 1.0)
			animation.end = clampf(animation.end, animation.start, 1.0)
			animation.ramp = clampf(animation.ramp, 0.0, 0.5)
			layer.animations.append(animation)
	for item in [["anchor", ANCHORS.size()], ["look", LOOKS.size()], ["orientation", ORIENTATIONS.size()],
		["part_mode", PART_MODES.size()], ["path", PATHS.size()], ["ease", EASES.size()], ["part_ease", EASES.size()],
		["deform_ease", EASES.size()], ["deform_axis", 3], ["forward_axis", 3], ["orbit_axis", 3], ["part_axis", 3]]:
		layer[item[0]] = clampi(layer[item[0]], 0, item[1] - 1)
	layer.first_phase = clampi(layer.first_phase, 0, PHASES.size() - 1)
	layer.last_phase = clampi(layer.last_phase, layer.first_phase, PHASES.size() - 1)
	for pair in [["start_pct", "end_pct"], ["pose_start_pct", "pose_end_pct"],
		["deform_start_pct", "deform_end_pct"], ["part_start_pct", "part_end_pct"]]:
		layer[pair[0]] = clampf(layer[pair[0]], 0.0, 1.0)
		layer[pair[1]] = clampf(layer[pair[1]], layer[pair[0]], 1.0)
	layer.part_count = clampi(layer.part_count, 1, 24)
	layer.trail_count = clampi(layer.trail_count, 0, 14)
	layer.sides = clampi(layer.sides, 3, 48)
	layer.detail = clampi(layer.detail, 3, 28)
	layer.sheet_columns = clampi(layer.sheet_columns, 1, 16)
	layer.sheet_rows = clampi(layer.sheet_rows, 1, 16)
	return layer


static func _normalize_fields(result: Dictionary, raw: Variant) -> Dictionary:
	if not raw is Dictionary:
		return result
	for key in result:
		var value: Variant = raw.get(key)
		match typeof(result[key]):
			TYPE_BOOL:
				if value is bool: result[key] = value
			TYPE_INT: result[key] = int(_number(value, result[key], -999999, 999999))
			TYPE_FLOAT: result[key] = _number(value, result[key], -10000, 10000)
			TYPE_STRING:
				if value is String: result[key] = value.left(512)
			TYPE_ARRAY:
				if value is Array and value.size() == 3 and result[key].size() == 3:
					for axis in 3:
						result[key][axis] = _number(value[axis], result[key][axis], -3600.0, 3600.0)
	return result


static func _number(value: Variant, fallback: float, minimum: float, maximum: float) -> float:
	if (value is float or value is int) and is_finite(value):
		return clampf(value, minimum, maximum)
	return fallback


static func save_draft(project: Dictionary, preset_path: String) -> void:
	if save_project(project, PRESET_DIR.path_join(".rascunho.json")) != OK:
		return
	var file := FileAccess.open(PRESET_DIR.path_join(".preset_atual"), FileAccess.WRITE)
	if file != null:
		file.store_string(preset_path)


static func draft_target() -> String:
	var file := FileAccess.open(PRESET_DIR.path_join(".preset_atual"), FileAccess.READ)
	if file == null:
		return ""
	var path := file.get_as_text().strip_edges()
	if path.get_base_dir() == PRESET_DIR and path.get_extension() == "json" and not path.get_file().begins_with(".") and FileAccess.file_exists(path):
		return path
	return ""

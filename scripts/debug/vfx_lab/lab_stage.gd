extends Node3D

const Data = preload("lab_data.gd")
const Meshes = preload("lab_meshes.gd")
const LAYER_SHADER = preload("lab_material.gdshader")

var camera: Camera3D
var _world: WorldEnvironment
var _actors: Array[Node3D] = []
var _actor_meshes: Array[MeshInstance3D] = []
var _actor_heights: Array[float] = [1.60, 2.0]
var _actor_radii: Array[float] = [0.28, 0.40]
var _swapped := false
var _distance := 6.8
var _orbit := Vector3(18.0, 16.0, 10.0)
var _ground: MeshInstance3D
var _grid: MeshInstance3D
var _direction: MeshInstance3D
var _effects := {}
var _geometry := {}
var _geometry_order: Array = []


func _ready() -> void:
	_world = WorldEnvironment.new()
	_world.environment = Environment.new()
	_world.environment.background_mode = Environment.BG_COLOR
	_world.environment.background_color = Color("#141d29")
	_world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_world.environment.ambient_light_color = Color("#b6c5d8")
	_world.environment.ambient_light_energy = 0.65
	add_child(_world)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-46.0, -23.0, 0.0)
	light.light_energy = 1.0
	add_child(light)

	_ground = MeshInstance3D.new()
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(180.0, 180.0)
	_ground.mesh = floor_mesh
	_ground.material_override = _surface(Color("#141d29"))
	_ground.position.y = -0.018
	add_child(_ground)
	_grid = _build_grid()
	add_child(_grid)
	_direction = MeshInstance3D.new()
	var axis_mesh := BoxMesh.new()
	axis_mesh.size = Vector3(1.0, 0.009, 0.028)
	_direction.mesh = axis_mesh
	_direction.material_override = _surface(Color("#51677c"))
	add_child(_direction)

	for index in 2:
		var actor := Node3D.new()
		add_child(actor)
		_actors.append(actor)
		var model := MeshInstance3D.new()
		model.mesh = CapsuleMesh.new()
		actor.add_child(model)
		_actor_meshes.append(model)
		var footing := MeshInstance3D.new()
		var footing_mesh := CylinderMesh.new()
		footing_mesh.height = 0.035
		footing.mesh = footing_mesh
		footing.position.y = 0.013
		actor.add_child(footing)
	camera = Camera3D.new()
	camera.fov = 41.0
	camera.current = true
	add_child(camera)
	_update_rig()


func configure(mirrored: bool, distance: float, height_a: float, height_b: float) -> void:
	_swapped = mirrored
	_distance = distance
	_actor_heights.assign([height_a, height_b])
	_actor_radii.assign([height_a * 0.175, height_b * 0.20])
	_update_rig()


func camera_view(yaw: float, pitch: float, distance: float) -> void:
	_orbit = Vector3(yaw, pitch, distance)
	_update_camera()


func environment_view(background: Color, grid_visible: bool, actors_visible: bool) -> void:
	_world.environment.background_color = background
	_ground.material_override.albedo_color = background
	_grid.visible = grid_visible
	_direction.visible = grid_visible
	for actor in _actors:
		actor.visible = actors_visible


func _update_rig() -> void:
	var side := -1.0 if _swapped else 1.0
	for index in 2:
		var height := _actor_heights[index]
		var radius := _actor_radii[index]
		var role := -1.0 if index == 0 else 1.0
		_actors[index].position = Vector3(role * side * _distance * 0.5, 0.0, role * side * _distance * 0.065)
		var capsule := _actor_meshes[index].mesh as CapsuleMesh
		capsule.height = height
		capsule.radius = radius
		capsule.radial_segments = 20
		_actor_meshes[index].position.y = height * 0.5 + 0.02
		_actor_meshes[index].material_override = _surface(Color("#49617b") if index == 0 else Color("#7b6554"))
		var footing := _actors[index].get_child(1) as MeshInstance3D
		var ring := footing.mesh as CylinderMesh
		ring.top_radius = radius + 0.24
		ring.bottom_radius = radius + 0.24
		footing.material_override = _surface(Color("#35516b") if index == 0 else Color("#655240"))
	_direction.scale.x = _actors[0].position.distance_to(_actors[1].position)
	_direction.rotation.y = -atan2(_actors[1].position.z - _actors[0].position.z,
		_actors[1].position.x - _actors[0].position.x)
	_update_camera()


func _update_camera() -> void:
	var yaw := deg_to_rad(_orbit.x)
	var pitch := deg_to_rad(_orbit.y)
	var radius := _orbit.z
	var center := Vector3.UP * minf(0.92, (_actor_heights[0] + _actor_heights[1]) * 0.28)
	camera.position = center + Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * radius
	camera.look_at(center)


func _build_grid() -> MeshInstance3D:
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_LINES, _surface(Color("#263444")))
	for step in range(-24, 25):
		var coordinate := step * 0.5
		mesh.surface_add_vertex(Vector3(coordinate, 0.0, -12.0))
		mesh.surface_add_vertex(Vector3(coordinate, 0.0, 12.0))
		mesh.surface_add_vertex(Vector3(-12.0, 0.0, coordinate))
		mesh.surface_add_vertex(Vector3(12.0, 0.0, coordinate))
	mesh.surface_end()
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	return instance


func _surface(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	return material


func present(project: Dictionary, begins: PackedFloat32Array, time: float, solo: Vector2i) -> void:
	var live := {}
	for group_index in project.groups.size():
		var group: Dictionary = project.groups[group_index]
		if not group.enabled or (solo.x >= 0 and solo.x != group_index):
			continue
		for layer_index in group.layers.size():
			var layer: Dictionary = group.layers[layer_index]
			if not layer.enabled or (solo.y >= 0 and solo.y != layer_index):
				continue
			var id := Vector2i(group_index, layer_index)
			var span := Data.layer_span(layer, begins)
			if span.y - span.x < 0.0001 or time < span.x or time > span.y + (layer.trail_time if layer.trail_count > 0 else 0.0):
				continue
			live[id] = true
			_present_layer(id, layer, span, time, project.seed, group_index * Data.MAX_LAYERS + layer_index)
	for id in _effects.keys():
		if not live.has(id):
			var root: Node3D = _effects[id].root
			root.queue_free()
			root.hide()
			_effects.erase(id)


func pose_at(layer: Dictionary, progress: float, part: int, seed_value: int) -> Dictionary:
	var count := int(layer.part_count)
	var fraction := float(part) / maxf(count - 1, 1.0)
	var delay := fraction * float(layer.part_stagger)
	var u := Data.interval(progress, delay, 1.0)
	var pose_t := Data.ease_value(Data.interval(u, layer.pose_start_pct, layer.pose_end_pct), layer.ease)
	var deform_t := Data.ease_value(Data.interval(u, layer.deform_start_pct, layer.deform_end_pct), layer.deform_ease)
	var a: Dictionary = layer.pose_start
	var b: Dictionary = layer.pose_end
	var offset := Data.vec(a.position).lerp(Data.vec(b.position), pose_t)
	var rotation := Data.vec(a.rotation).lerp(Data.vec(b.rotation), pose_t)
	var scale := Data.vec(a.scale).lerp(Data.vec(b.scale), pose_t)
	var fade_in := Data.interval(u, 0.0, layer.fade_in) if layer.fade_in > 0.0 else 1.0
	var fade_out := 1.0 - Data.interval(u, 1.0 - float(layer.fade_out), 1.0) if layer.fade_out > 0.0 else 1.0
	var alpha := lerpf(layer.opacity_start, layer.opacity_end, u) * fade_in * fade_out
	var position := _path(layer, pose_t)
	var tangent := _path(layer, pose_t + 0.001) - _path(layer, pose_t - 0.001)
	var main_axis := _heading(_actors[1].position - _actors[0].position)
	var oriented := _orientation(layer, position, tangent, main_axis)
	var animated := _animations(layer.animations, u, seed_value + part)
	offset += animated.offset
	rotation += animated.rotation
	scale *= animated.scale
	alpha *= animated.alpha

	if count > 1:
		var parts_t := Data.ease_value(Data.interval(u, layer.part_start_pct, layer.part_end_pct), layer.part_ease)
		var separation := lerpf(layer.part_radius, layer.part_end_radius, parts_t)
		var angle := float(part) * TAU / count
		var perturb := _random(seed_value, part)
		if layer.part_mode == 4:
			angle += perturb * 1.3
		var radial := Vector3(cos(angle), 0.0, sin(angle))
		if layer.part_mode in [1, 2, 3]:
			radial = Vector3.ZERO
			radial[int(layer.part_mode) - 1] = (fraction - 0.5) * 2.0
		elif layer.part_axis == 0:
			radial = Vector3(0.0, cos(angle), sin(angle))
		elif layer.part_axis == 2:
			radial = Vector3(cos(angle), sin(angle), 0.0)
		var variance := 1.0 + perturb * float(layer.part_variation)
		offset += radial * separation * variance
		offset.y += sin(clampf(parts_t, 0.0, 1.0) * PI * 0.86) * layer.part_lift * (0.76 + perturb * 0.24)
		rotation[int(layer.part_axis)] += layer.part_rotation * parts_t * (0.5 + fraction)
		scale *= maxf(0.03, layer.part_size * variance)

	var r := Basis.from_euler(rotation * PI / 180.0)
	var shape_scale := scale.clamp(Vector3.ONE * 0.003, Vector3.ONE * 35.0)
	var transform := Transform3D(oriented * r * Basis.from_scale(shape_scale), position + main_axis * offset)
	var sculpt := {}
	for key in ["tip", "tip_power", "base", "bulge", "flat", "twist", "bend", "stretch", "shear", "wave", "wave_frequency"]:
		sculpt[key] = lerpf(a[key], b[key], deform_t)
	return {"transform": transform, "alpha": clampf(alpha, 0.0, 1.0) if progress >= delay else 0.0,
		"color": Data.color(layer.color_start).lerp(Data.color(layer.color_end), u),
		"emission": lerpf(layer.emission_start, layer.emission_end, u), "progress": u, "sculpt": sculpt}


func _path(layer: Dictionary, value: float) -> Vector3:
	var source: Vector3 = _actors[0].position + Vector3.UP * _actor_heights[0] * layer.height_ratio
	var target: Vector3 = _actors[1].position + Vector3.UP * _actor_heights[1] * layer.height_ratio
	var horizontal := _heading(target - source)
	var orbit_angle: float = deg_to_rad(layer.orbit_angle) + value * TAU * layer.orbit_turns
	var orbit: Vector3 = Vector3(cos(orbit_angle), 0.0, sin(orbit_angle)) * layer.orbit_radius
	if layer.orbit_axis == 0:
		orbit = Vector3(0.0, orbit.x, orbit.z)
	elif layer.orbit_axis == 2:
		orbit = Vector3(orbit.x, orbit.z, 0.0)
	var position := source
	match layer.anchor:
		1: position = target
		2: position = source.lerp(target, 0.5)
		3:
			var begin := source.lerp(target, layer.travel_start)
			var finish := source.lerp(target, layer.travel_end)
			if layer.path == 1:
				var first := begin.lerp(finish, 1.0 / 3.0) + horizontal * Data.vec(layer.handle_start)
				var second := begin.lerp(finish, 2.0 / 3.0) + horizontal * Data.vec(layer.handle_end)
				position = begin.bezier_interpolate(first, second, finish, value)
			else:
				var curve := sin(value * PI)
				position = begin.lerp(finish, value)
				position += Vector3.UP * curve * layer.arc_height + horizontal.z * curve * layer.arc_side
	return position + horizontal * orbit


func _heading(direction: Vector3) -> Basis:
	direction.y = 0.0
	var x := direction.normalized() if direction.length_squared() > 0.000001 else Vector3.RIGHT
	return Basis(x, Vector3.UP, x.cross(Vector3.UP))


func _orientation(layer: Dictionary, position: Vector3, tangent: Vector3, default: Basis) -> Basis:
	if layer.orientation == 0:
		return default
	var direction := tangent
	match layer.orientation:
		2:
			direction = _actors[0].position + Vector3.UP * _actor_heights[0] * layer.height_ratio - position
		3:
			direction = _actors[1].position + Vector3.UP * _actor_heights[1] * layer.height_ratio - position
		4:
			direction = camera.position - position
	if direction.length_squared() < 0.000001:
		return default
	var x := direction.normalized()
	var ref := Vector3.UP if absf(x.y) < 0.999 else default.z
	var z := x.cross(ref).normalized()
	var y := z.cross(x)
	match int(layer.forward_axis):
		1: return Basis(-y, x, z)
		2: return Basis(-z, y, x)
	return Basis(x, y, z)


func _animations(animations: Array, progress: float, seed_value: int) -> Dictionary:
	var result := {"offset": Vector3.ZERO, "rotation": Vector3.ZERO, "scale": Vector3.ONE, "alpha": 1.0}
	for animation in animations:
		var u := Data.interval(progress, animation.start, animation.end)
		var t := Data.ease_value(u, animation.ease)
		var angle: float = t * animation.cycles * TAU
		var amount := float(animation.amount)
		var hold: bool = animation.hold and animation.kind in [1, 2, 3, 4, 9, 10, 13, 15]
		var amp := 1.0
		if not hold and animation.ramp > 0.0:
			amp = minf(Data.interval(u, 0.0, animation.ramp), 1.0 - Data.interval(u, 1.0 - float(animation.ramp), 1.0))
		var wave := t if hold else sin(angle)
		var motion := amount * amp * wave
		var travelled := amount * t
		var axis := int(animation.axis)
		var other := (axis + 1) % 3
		var third := (axis + 2) % 3
		match int(animation.kind):
			0: result.rotation[axis] += travelled * 360.0
			1, 15: result.rotation[axis] += motion * 90.0
			2: result.scale *= maxf(0.03, 1.0 + motion)
			3: result.offset[axis] += absf(motion)
			4: result.offset[axis] += (motion if hold else amount * amp * (1.0 - cos(angle)) * 0.5)
			5: result.offset[axis] += sin(angle * (1.0 + absf(_random(seed_value, 5)))) * amount * amp
			6, 14:
				var radius := amount * amp * (t if animation.kind == 14 else 1.0)
				result.offset[other] += (cos(angle) - 1.0) * radius
				result.offset[third] += sin(angle) * radius
			7: result.alpha *= lerpf(1.0, clampf(t, 0.0, 1.0), clampf(amount, 0.0, 1.0))
			8: result.alpha *= 1.0 - clampf(t * amount, 0.0, 1.0)
			9, 10:
				var factor := maxf(0.05, 1.0 + motion * (1.0 if animation.kind == 9 else -1.0))
				result.scale[axis] *= factor
				result.scale[other] /= sqrt(factor)
				result.scale[third] /= sqrt(factor)
			11: result.scale *= maxf(0.03, 1.0 + travelled)
			12: result.offset[axis] += travelled
			13: result.offset[axis] += motion
			16: result.rotation[axis] += sin(angle * (1.0 + absf(_random(seed_value, 9)))) * amount * amp * 90.0
	return result


func _present_layer(id: Vector2i, layer: Dictionary, span: Vector2, time: float, seed_value: int, order: int) -> void:
	var geom := Meshes.geometry_id(layer)
	var settings := [layer.shape, layer.look, layer.rim, layer.bands, layer.erosion, layer.noise_scale, layer.texture,
		layer.sheet_columns, layer.sheet_rows, layer.deform_axis]
	var state: Dictionary = _effects.get(id, {})
	if state.is_empty() or state.geom != geom:
		if not state.is_empty():
			state.root.hide()
			state.root.queue_free()
		var root := Node3D.new()
		add_child(root)
		state = {"root": root, "geom": geom, "settings": [], "pieces": _cached_meshes(layer, geom),
			"nodes": [], "material": ShaderMaterial.new()}
		state.material.shader = LAYER_SHADER
		_effects[id] = state
	if settings != state.settings:
		_set_material(state.material, layer)
		state.settings = settings
	var use_model_material: bool = layer.look == 3 and not layer.model.is_empty()
	var opacity := float(layer.trail_opacity)
	var trail_count := int(layer.trail_count)
	var next := 0
	for echo in trail_count + 1:
		var fraction := float(echo) / maxf(trail_count, 1)
		var sampled := time - fraction * float(layer.trail_time)
		if sampled < span.x or sampled > span.y:
			continue
		var u := Data.interval(sampled, span.x, span.y)
		for part in int(layer.part_count):
			var pose := pose_at(layer, u, part, seed_value)
			pose.alpha *= 1.0 if echo == 0 else opacity * pow(1.0 - fraction * 0.96, 1.4)
			if pose.alpha < 0.003:
				continue
			var shrink := lerpf(1.0, layer.trail_scale, fraction)
			for piece in state.pieces:
				var mesh := _borrow_mesh(state, next, piece)
				mesh.transform = (pose.transform as Transform3D).scaled_local(Vector3.ONE * shrink) * (piece.transform as Transform3D)
				mesh.sorting_offset = -order * 0.00001 - echo * 0.000025
				mesh.visible = true
				var original := use_model_material and echo == 0
				mesh.material_override = null if original else state.material
				if not original:
					_assign_pose_shader(mesh, pose)
				next += 1
	for index in range(next, state.nodes.size()):
		state.nodes[index].hide()


func _cached_meshes(layer: Dictionary, geom: Array) -> Array[Dictionary]:
	if not _geometry.has(geom):
		if _geometry_order.size() >= 40:
			_geometry.erase(_geometry_order.pop_front())
		_geometry[geom] = Meshes.build(layer)
		_geometry_order.append(geom)
	return _geometry[geom]


func _borrow_mesh(state: Dictionary, index: int, piece: Dictionary) -> MeshInstance3D:
	if index >= state.nodes.size():
		var created := MeshInstance3D.new()
		created.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		created.extra_cull_margin = 4.0
		state.root.add_child(created)
		state.nodes.append(created)
	var mesh := state.nodes[index] as MeshInstance3D
	if mesh.mesh != piece.mesh:
		mesh.mesh = piece.mesh
		var materials: Array = piece.get("materials", [])
		for surface in piece.mesh.get_surface_count():
			mesh.set_surface_override_material(surface, materials[surface] if surface < materials.size() else null)
	return mesh


func _set_material(material: ShaderMaterial, layer: Dictionary) -> void:
	material.set_shader_parameter("look", 0 if layer.look == 3 else int(layer.look))
	for property in ["rim", "bands", "erosion", "noise_scale", "deform_axis"]:
		material.set_shader_parameter(property, float(layer[property]))
	var texture: Texture2D
	if layer.shape == "flipbook" and layer.model.is_empty() and not layer.texture.is_empty() and layer.texture.begins_with("res://") and ResourceLoader.exists(layer.texture, "Texture2D"):
		texture = ResourceLoader.load(layer.texture, "Texture2D") as Texture2D
	material.set_shader_parameter("textured", texture != null)
	if texture != null:
		material.set_shader_parameter("sheet", texture)
	material.set_shader_parameter("sheet_grid", Vector2(layer.sheet_columns, layer.sheet_rows))


func _assign_pose_shader(mesh: MeshInstance3D, pose: Dictionary) -> void:
	var sculpt: Dictionary = pose.sculpt
	var tint: Color = pose.color
	tint.a = pose.alpha
	mesh.set_instance_shader_parameter("tint_alpha", tint)
	mesh.set_instance_shader_parameter("sculpt_a", Vector4(sculpt.tip, maxf(0.05, sculpt.tip_power), sculpt.base, sculpt.bulge))
	mesh.set_instance_shader_parameter("sculpt_b", Vector4(sculpt.flat, deg_to_rad(sculpt.twist), sculpt.bend, sculpt.stretch))
	mesh.set_instance_shader_parameter("sculpt_c", Vector4(sculpt.shear, sculpt.wave, sculpt.wave_frequency, 0.0))
	mesh.set_instance_shader_parameter("surface_clock", Vector4(pose.emission, pose.progress, 0.0, 0.0))


func active_count() -> int:
	var result := 0
	for state in _effects.values():
		for node in state.nodes:
			if node.visible:
				result += 1
	return result


static func _random(seed_value: int, part: int) -> float:
	var h := hash(Vector2i(seed_value, part))
	return float(h & 65535) / 32767.5 - 1.0


func actor_locations() -> Array[Vector3]:
	return [_actors[0].position + Vector3.UP * (_actor_heights[0] + 0.16),
		_actors[1].position + Vector3.UP * (_actor_heights[1] + 0.16)]


func actors_visible() -> bool:
	return _actors[0].visible

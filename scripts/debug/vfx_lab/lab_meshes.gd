extends RefCounted

const SHAPES := {
	"sphere": "Esfera", "capsule": "Cápsula", "box": "Cubo", "cylinder": "Cilindro",
	"cone": "Cone", "pyramid": "Pirâmide", "prism": "Prisma", "diamond": "Octaedro",
	"torus": "Toro", "arc": "Arco", "spiral": "Espiral", "wave": "Onda", "zigzag": "Zigue-zague",
	"tube": "Tubo aberto", "dome": "Cúpula", "crown": "Coroa", "star": "Estrela",
	"slash": "Lâmina curva", "cross": "Cruz", "flipbook": "Flipbook 3D",
	"square": "Quadrado", "rhombus": "Losango", "triangle": "Triângulo", "pentagon": "Pentágono",
	"hexagon": "Hexágono", "octagon": "Octógono", "crown3d": "Coroa 3D", "crescent": "Meia-lua",
}


static func geometry_id(layer: Dictionary) -> Array:
	if not layer.model.is_empty():
		return ["model", layer.model]
	return [layer.shape, layer.sides, layer.detail, layer.profile, layer.sweep, layer.thickness]


static func build(layer: Dictionary) -> Array[Dictionary]:
	if not layer.model.is_empty():
		var imported := model_pieces(layer.model)
		if not imported.is_empty():
			return imported
	var mesh := _primitive(layer)
	return [{"mesh": mesh, "transform": Transform3D.IDENTITY}]


static func _primitive(layer: Dictionary) -> Mesh:
	var sides := int(layer.sides)
	var detail := int(layer.detail)
	match layer.shape:
		"sphere":
			var obj := SphereMesh.new()
			obj.radial_segments = sides
			obj.rings = detail
			return obj
		"capsule":
			var obj := CapsuleMesh.new()
			obj.radius = 0.29
			obj.height = 1.0
			obj.radial_segments = sides
			obj.rings = detail
			return obj
		"box":
			var obj := BoxMesh.new()
			obj.subdivide_width = detail
			obj.subdivide_height = detail
			obj.subdivide_depth = detail
			return obj
		"cone", "pyramid", "prism", "cylinder":
			var obj := CylinderMesh.new()
			obj.radial_segments = sides
			if layer.shape == "pyramid":
				obj.radial_segments = 4
			elif layer.shape == "prism":
				obj.radial_segments = 3
			obj.rings = detail
			obj.height = 1.0
			if layer.shape in ["cone", "pyramid"]:
				obj.top_radius = 0.0
			return obj
		"star", "crown", "cross", "square", "rhombus", "triangle", "pentagon", "hexagon", "octagon":
			return _extruded_shape(layer)
		"diamond":
			return _octahedron()
		"crown3d":
			return _volume_crown(layer)
		"tube":
			var obj := CylinderMesh.new()
			obj.cap_bottom = false
			obj.cap_top = false
			obj.height = 1.0
			obj.top_radius = clampf(layer.profile, 0.05, 0.9)
			obj.radial_segments = sides
			obj.rings = detail
			return obj
		"dome":
			var data := MotionShapes.shell(Vector3(0, 0.5, 0), Vector3.DOWN, 0.85,
				0.5, clampf(layer.profile, 0.12, 0.95), detail, sides)
			var shell := ArrayMesh.new()
			MotionMesh.upload(shell, data)
			return shell
		"flipbook":
			return QuadMesh.new()
	return _tube_shape(layer)


static func _tube_shape(layer: Dictionary) -> Mesh:
	var points := PackedVector3Array()
	var radii := PackedFloat32Array()
	var detail := maxi(8, int(layer.detail) * 2)
	var sweep := deg_to_rad(layer.sweep)
	if layer.shape == "torus":
		sweep = TAU
	var radius := clampf(layer.thickness, 0.01, 0.8) * 0.25
	# Full circles repeat the start. The tube frame interpolates its tangent at the seam.
	for i in detail + 1:
		var u := float(i) / detail
		var theta := sweep * u
		var p := Vector3(0.39 * cos(theta), 0.0, 0.39 * sin(theta))
		var width := radius
		match layer.shape:
			"spiral":
				p = Vector3(0.37 * cos(theta), u - 0.5, 0.37 * sin(theta))
			"wave":
				p = Vector3(u - 0.5, layer.profile * 0.4 * sin(theta), 0.18 * cos(theta))
			"zigzag":
				p = Vector3(u - 0.5, layer.profile * 0.4 * (absf(fposmod(theta, TAU) / PI - 1.0) * 2.0 - 1.0), 0.0)
			"slash", "crescent":
				var taper := maxf(0.025, sin(PI * u))
				width *= pow(taper, 0.55) * (1.8 if layer.shape == "slash" else 3.4)
		points.append(p)
		radii.append(width)
	var intensity := PackedFloat32Array()
	var dissolve := PackedFloat32Array()
	for i in points.size():
		intensity.append(1.0)
		dissolve.append(0.0)
	var data := MotionMesh.tube(points, radii, dissolve, intensity, int(layer.sides))
	var mesh := ArrayMesh.new()
	MotionMesh.upload(mesh, data)
	return mesh


static func _extruded_shape(layer: Dictionary) -> Mesh:
	var count := maxi(3, roundi(int(layer.sides) * 0.33))
	var depth := clampf(layer.thickness, 0.03, 0.95)
	var profile := clampf(layer.profile, 0.10, 0.90)
	var outline := PackedVector2Array()
	match layer.shape:
		"cross":
			var a := 0.5 * profile
			outline = PackedVector2Array([Vector2(-a, -0.5), Vector2(a, -0.5), Vector2(a, -a),
				Vector2(0.5, -a), Vector2(0.5, a), Vector2(a, a), Vector2(a, 0.5),
				Vector2(-a, 0.5), Vector2(-a, a), Vector2(-0.5, a), Vector2(-0.5, -a), Vector2(-a, -a)])
		"square":
			outline = PackedVector2Array([Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5)])
		"rhombus":
			outline = PackedVector2Array([Vector2(0.0, -0.5), Vector2(0.36, 0.0), Vector2(0.0, 0.5), Vector2(-0.36, 0.0)])
		"triangle", "pentagon", "hexagon", "octagon":
			var corners: int = {"triangle": 3, "pentagon": 5, "hexagon": 6, "octagon": 8}[layer.shape]
			for i in corners:
				var angle := float(i) / corners * TAU + PI * 0.5
				outline.append(Vector2(cos(angle), sin(angle)) * 0.5)
		"crown":
			outline.append(Vector2(-0.5, -0.5))
			outline.append(Vector2(0.5, -0.5))
			for index in count * 2 + 1:
				var x := 0.5 - float(index) / (count * 2)
				outline.append(Vector2(x, 0.5 if index % 2 == 0 else profile - 0.5))
		_:
			for index in count * 2:
				var angle := float(index) * PI / count
				var radius := 0.5 if index % 2 == 0 else 0.5 * profile
				outline.append(Vector2(cos(angle), sin(angle)) * radius)

	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_smooth_group(-1)
	var triangles := Geometry2D.triangulate_polygon(outline)
	for i in range(0, triangles.size(), 3):
		for j in [0, 2, 1]:
			var p := outline[triangles[i + j]]
			surface.add_vertex(Vector3(p.x, p.y, depth * 0.5))
		for j in [0, 1, 2]:
			var p := outline[triangles[i + j]]
			surface.add_vertex(Vector3(p.x, p.y, -depth * 0.5))
	for i in outline.size():
		var j := (i + 1) % outline.size()
		var a := Vector3(outline[i].x, outline[i].y, depth * 0.5)
		var b := Vector3(outline[j].x, outline[j].y, depth * 0.5)
		var c := Vector3(outline[i].x, outline[i].y, -depth * 0.5)
		var d := Vector3(outline[j].x, outline[j].y, -depth * 0.5)
		for vertex in [a, b, c, b, d, c]:
			surface.add_vertex(vertex)
	surface.generate_normals()
	return surface.commit()


static func model_pieces(path: String) -> Array[Dictionary]:
	var pieces: Array[Dictionary] = []
	if not path.begins_with("res://") or not ResourceLoader.exists(path):
		return pieces
	var resource := ResourceLoader.load(path)
	if resource is Mesh:
		pieces.append({"mesh": resource, "transform": Transform3D.IDENTITY})
	elif resource is PackedScene:
		var root: Node = resource.instantiate(PackedScene.GEN_EDIT_STATE_DISABLED)
		if root is Node3D:
			_collect_meshes(root, Transform3D.IDENTITY, pieces)
		root.free()
	if pieces.is_empty():
		return pieces
	var bounds: AABB = (pieces[0].transform as Transform3D) * (pieces[0].mesh as Mesh).get_aabb()
	for piece in pieces:
		bounds = bounds.merge((piece.transform as Transform3D) * (piece.mesh as Mesh).get_aabb())
	var size := maxf(bounds.size[bounds.size.max_axis_index()], 0.001)
	var normalize := Transform3D(Basis.from_scale(Vector3.ONE / size), -bounds.get_center() / size)
	var baked := ArrayMesh.new()
	for piece in pieces:
		var source := piece.mesh as Mesh
		var materials: Array = piece.get("materials", [])
		for index in source.get_surface_count():
			if source is ArrayMesh and source.surface_get_primitive_type(index) != Mesh.PRIMITIVE_TRIANGLES:
				continue
			var surface := SurfaceTool.new()
			surface.append_from(source, index, normalize * (piece.transform as Transform3D))
			surface.set_material(materials[index] if index < materials.size() else source.surface_get_material(index))
			surface.commit(baked)
	if baked.get_surface_count() == 0:
		return []
	return [{"mesh": baked, "transform": Transform3D.IDENTITY}]


static func _collect_meshes(node: Node, parent_xform: Transform3D, pieces: Array[Dictionary]) -> void:
	var xform := parent_xform
	if node is Node3D:
		xform = parent_xform * node.transform
	if node is MeshInstance3D and node.mesh != null:
		var materials: Array[Material] = []
		for i in node.mesh.get_surface_count():
			materials.append(node.get_active_material(i))
		pieces.append({"mesh": node.mesh, "transform": xform, "materials": materials})
	for child in node.get_children():
		_collect_meshes(child, xform, pieces)


static func assets(directory: String, extensions: PackedStringArray) -> PackedStringArray:
	var result := PackedStringArray()
	for filename in DirAccess.get_files_at(directory):
		var resource_name := filename.trim_suffix(".import").trim_suffix(".remap")
		var path := directory.path_join(resource_name)
		if resource_name.get_extension().to_lower() in extensions and not result.has(path) and ResourceLoader.exists(path):
			result.append(path)
	for child in DirAccess.get_directories_at(directory):
		if not child.begins_with("."):
			result.append_array(assets(directory.path_join(child), extensions))
	result.sort()
	return result


static func _octahedron() -> Mesh:
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	mesh.set_smooth_group(-1)
	var equator := [Vector3.RIGHT, Vector3.FORWARD, Vector3.LEFT, Vector3.BACK]
	for i in 4:
		var a: Vector3 = equator[i] * 0.5
		var b: Vector3 = equator[(i + 1) % 4] * 0.5
		for vertex in [a, Vector3.UP * 0.5, b, b, Vector3.DOWN * 0.5, a]:
			mesh.add_vertex(vertex)
	mesh.generate_normals()
	return mesh.commit()


static func _volume_crown(layer: Dictionary) -> Mesh:
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segments := maxi(6, int(layer.sides) - int(layer.sides) % 2)
	var inner := 0.5 - clampf(layer.thickness, 0.02, 0.8) * 0.38
	for i in segments:
		var a := Vector3(cos(TAU * i / segments), 0, sin(TAU * i / segments))
		var b := Vector3(cos(TAU * (i + 1) / segments), 0, sin(TAU * (i + 1) / segments))
		var top_a: Vector3 = Vector3.UP * (0.5 if i % 2 == 0 else layer.profile - 0.5)
		var top_b: Vector3 = Vector3.UP * (0.5 if i % 2 == 1 else layer.profile - 0.5)
		var floor_offset := Vector3.DOWN * 0.5
		_quad(builder, a * 0.5 + floor_offset, b * 0.5 + floor_offset, b * 0.5 + top_b, a * 0.5 + top_a)
		_quad(builder, b * inner + floor_offset, a * inner + floor_offset, a * inner + top_a, b * inner + top_b)
		_quad(builder, a * 0.5 + top_a, b * 0.5 + top_b, b * inner + top_b, a * inner + top_a)
		_quad(builder, b * 0.5 + floor_offset, a * 0.5 + floor_offset, a * inner + floor_offset, b * inner + floor_offset)
	builder.generate_normals()
	return builder.commit()


static func _quad(builder: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for vertex in [a, b, c, a, c, d]:
		builder.add_vertex(vertex)

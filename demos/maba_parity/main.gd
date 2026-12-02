# Fast Godot MABA 3 upscaler parity scene.
#
# Deterministic, all-procedural scene with high-frequency textures used to A/B the
# MABA 3 temporal upscaler against bilinear / FSR 1 / FSR 2 and a native-resolution
# reference, both natively and on WebGPU.  Options are passed as key=value pairs
# (native: after `--`; web: in the URL query, read through JavaScriptBridge).
#
#   mode=0 bilinear, 1 FSR 1, 2 FSR 2, 6 MABA 3
#   scale=0.5 / 0.59 / 0.67 / 0.77 / 1.0
#   phase=static|motion     (motion: fixed per-frame camera orbit + moving object)
#   settle=<frames>         frames rendered before the first shot (default 120)
#   shots=<n>               consecutive shots uploaded (default 2, for stability)
#   tag=<name>              shot name prefix
#   upload=<url>            optional HTTP POST target for the screenshots
#
# The scene prints [MABA] lines and exits by itself (native and web: quit=1 by
# default when `upload` is not set, else it waits for the uploads and quits).

extends Node3D

const CHECKER_SIZE := 64
const GRID_SIZE := 64

var _args := {}
var _phase := "static"
var _frame := 0
var _camera: Camera3D
var _mover: MeshInstance3D
var _mover_base := Vector3(-1.6, 1.0, 0.6)
var _settle := 120
var _shots := 2
var _tag := "native"
var _upload_url := ""

func _ready() -> void:
	_args = _query()
	_phase = str(_args.get("phase", "static"))
	_settle = int(_args.get("settle", "120"))
	_shots = int(_args.get("shots", "2"))
	_tag = str(_args.get("tag", "native"))
	_upload_url = str(_args.get("upload", ""))
	var mode := int(_args.get("mode", "0"))
	var scale := float(_args.get("scale", "1.0"))

	# Optional window size override (e.g. res=2560x1440 for a supersampled reference).
	var res_arg := str(_args.get("res", ""))
	if res_arg != "":
		var parts := res_arg.split("x")
		if parts.size() == 2:
			get_window().size = Vector2i(int(parts[0]), int(parts[1]))

	_build_scene()
	_apply_camera_pose()

	var vp := get_viewport()
	vp.msaa_3d = Viewport.MSAA_DISABLED
	vp.use_taa = false
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	# RSE::VIEWPORT_SCALING_3D_MODE_* / Viewport.SCALING_3D_MODE_*: MABA = 6.
	vp.set("scaling_3d_mode", mode)
	vp.scaling_3d_scale = scale

	print("[MABA] ready driver=%s adapter=%s mode=%d scale=%.3f phase=%s settle=%d shots=%d size=%s window=%s" % [
		RenderingServer.get_current_rendering_driver_name(),
		RenderingServer.get_video_adapter_name(),
		mode, scale, _phase, _settle, _shots, str(vp.get_visible_rect().size), str(get_window().size)])

	await get_tree().process_frame
	for _i in _settle:
		await get_tree().process_frame

	for s in _shots:
		var img: Image = await _capture()
		if img != null:
			await _finish_shot("%s_s%d" % [_tag, s + 1], img)
		else:
			print("[MABA] capture failed shot=%d" % (s + 1))
		await RenderingServer.frame_post_draw

	print("[MABA] done")
	await get_tree().process_frame
	print("[MABA] quit")
	get_tree().quit()

func _process(_delta: float) -> void:
	_frame += 1
	if _phase == "motion":
		# Fixed per-frame motion: angle and object offset depend on the frame counter
		# only, so the same frame index has the same pose on every run/platform.
		_apply_camera_pose()
		var t := float(_frame) * 0.035
		_mover.position = _mover_base + Vector3(sin(t) * 0.9, 0.0, 0.0)

func _apply_camera_pose() -> void:
	if _camera == null:
		return
	var yaw := 0.0
	if _phase == "motion":
		yaw = deg_to_rad(sin(float(_frame) * 0.02) * 18.0)
	var radius := 6.8
	var pos := Vector3(sin(yaw) * radius, 2.4, cos(yaw) * radius)
	_camera.position = pos
	_camera.look_at_from_position(pos, Vector3(0.0, 1.0, 0.0), Vector3.UP)

func _query() -> Dictionary:
	var d := {}
	if OS.has_feature("web"):
		var raw := str(JavaScriptBridge.eval("location.search", true))
		if raw.begins_with("?"):
			raw = raw.substr(1)
		for pair in raw.split("&"):
			if pair.is_empty():
				continue
			var parts := pair.split("=")
			d[parts[0].uri_decode()] = parts[1].uri_decode() if parts.size() > 1 else "1"
	else:
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--") and arg.contains("="):
				var eq := arg.find("=")
				d[arg.substr(2, eq - 2)] = arg.substr(eq + 1)
	return d

func _checker_texture(cell: int, dark: Color, light: Color) -> ImageTexture:
	var img := Image.create(CHECKER_SIZE, CHECKER_SIZE, false, Image.FORMAT_RGB8)
	for y in CHECKER_SIZE:
		for x in CHECKER_SIZE:
			var on := ((x / cell) + (y / cell)) % 2 == 0
			img.set_pixel(x, y, light if on else dark)
	return ImageTexture.create_from_image(img)

func _grid_texture(step: int) -> ImageTexture:
	var img := Image.create(GRID_SIZE, GRID_SIZE, false, Image.FORMAT_RGB8)
	for y in GRID_SIZE:
		for x in GRID_SIZE:
			var on := (x % step == 0) or (y % step == 0)
			img.set_pixel(x, y, Color(0.92, 0.92, 0.96) if on else Color(0.16, 0.18, 0.24))
	return ImageTexture.create_from_image(img)

func _textured_material(tex: Texture2D, uv_scale: Vector3, roughness: float = 0.75) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.uv1_scale = uv_scale
	m.roughness = roughness
	m.metallic = 0.0
	return m

func _build_scene() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.05, 0.07, 0.10)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.30, 0.34, 0.40)
	env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 6.0
	env.glow_enabled = false
	env.ssao_enabled = false
	env.ssil_enabled = false
	env.ssr_enabled = false
	env.sdfgi_enabled = false
	env.volumetric_fog_enabled = false
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, -28, 0)
	sun.light_energy = 2.0
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 40.0
	add_child(sun)

	var checker := _checker_texture(4, Color(0.06, 0.07, 0.09), Color(0.95, 0.95, 0.98))
	var checker_big := _checker_texture(8, Color(0.55, 0.12, 0.08), Color(0.95, 0.82, 0.25))
	var grid := _grid_texture(4)

	var floor_mesh := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(40.0, 40.0)
	floor_mesh.mesh = pm
	floor_mesh.material_override = _textured_material(checker, Vector3(10, 10, 1), 0.85)
	add_child(floor_mesh)

	# High-frequency wall and props.
	var wall_mesh := MeshInstance3D.new()
	var wall := PlaneMesh.new()
	wall.size = Vector2(18.0, 8.0)
	wall_mesh.mesh = wall
	wall_mesh.position = Vector3(0.0, 4.0, -6.0)
	wall_mesh.material_override = _textured_material(grid, Vector3(6, 3, 1), 0.7)
	add_child(wall_mesh)

	var prop_a := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(1.6, 1.6, 1.6)
	prop_a.mesh = box
	prop_a.position = Vector3(1.9, 0.8, 0.4)
	prop_a.rotation_degrees = Vector3(0, 22, 0)
	prop_a.material_override = _textured_material(checker_big, Vector3(3, 3, 3), 0.55)
	add_child(prop_a)

	var prop_b := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.9
	sphere.height = 1.8
	prop_b.mesh = sphere
	prop_b.position = Vector3(-1.6, 0.9, -1.4)
	prop_b.material_override = _textured_material(grid, Vector3(3, 3, 3), 0.35)
	add_child(prop_b)

	# Moving object for the per-pixel motion-vector path (camera-only reprojection
	# would leave it at its old position / ghost).
	_mover = MeshInstance3D.new()
	var mover_mesh := BoxMesh.new()
	mover_mesh.size = Vector3(0.7, 1.4, 0.7)
	_mover.mesh = mover_mesh
	_mover.position = _mover_base
	var mover_mat := StandardMaterial3D.new()
	mover_mat.albedo_color = Color(0.10, 0.65, 0.95)
	mover_mat.emission_enabled = true
	mover_mat.emission = Color(0.05, 0.35, 0.6)
	mover_mat.emission_energy_multiplier = 2.0
	_mover.material_override = mover_mat
	add_child(_mover)

	_camera = Camera3D.new()
	_camera.fov = 60.0
	_camera.near = 0.1
	_camera.far = 250.0
	add_child(_camera)
	_camera.make_current()

func _capture() -> Image:
	for _attempt in 240:
		var img: Image = get_viewport().get_texture().get_image()
		if img != null and img.get_width() > 0:
			print("[MABA] capture frame=%d camera=%s" % [_frame, str(_camera.global_transform)])
			return img
		await RenderingServer.frame_post_draw
	return null

func _finish_shot(shot_name: String, img: Image) -> void:
	var path := "user://%s.png" % shot_name
	var err := img.save_png(path)
	print("[MABA] shot name=%s frame=%d size=%s file=%s err=%s" % [
		shot_name, _frame, str(img.get_size()), ProjectSettings.globalize_path(path), error_string(err)])
	if _upload_url != "":
		await _upload(shot_name, img)

func _upload(shot_name: String, img: Image) -> void:
	var http := HTTPRequest.new()
	http.timeout = 120.0
	add_child(http)
	var url := "%s?name=%s" % [_upload_url, shot_name]
	var body := Marshalls.raw_to_base64(img.save_png_to_buffer())
	var err := http.request(url, PackedStringArray(["Content-Type: text/plain"]), HTTPClient.METHOD_POST, body)
	if err == OK:
		await http.request_completed
	print("[MABA] upload name=%s err=%s" % [shot_name, error_string(err)])
	http.queue_free()

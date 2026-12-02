extends Node

const DEFAULT_UPLOAD := "http://127.0.0.1:8424/"

var _upload_url := DEFAULT_UPLOAD

var _env: Environment
var _voxel: VoxelGI
var _camera: Camera3D
var _lights := {}


func _ready() -> void:
	var q := _query()
	if str(q.get("bake", "0")) == "1":
		await _bake_voxelgi()
		get_tree().quit()
		return
	await get_tree().process_frame
	_build()
	if str(q.get("dp", "0")) == "1":
		(_lights["omni"] as OmniLight3D).omni_shadow_mode = OmniLight3D.SHADOW_DUAL_PARABOLOID
		print("[SHADOWTEST] omni shadow mode forced to DUAL_PARABOLOID")
	if str(q.get("debug", "")) == "shadow":
		get_viewport().debug_draw = Viewport.DEBUG_DRAW_SHADOW_ATLAS
		print("[SHADOWTEST] debug draw: shadow atlas")
	await get_tree().process_frame
	var gis: Array = str(q.get("gi", "none,sdfgi,voxelgi")).split(",")
	var types: Array = str(q.get("types", "directional,spot,omni")).split(",")
	var shadows: Array = str(q.get("shadow", "1,0")).split(",")
	var tag := str(q.get("tag", "lt"))
	_upload_url = str(q.get("upload", DEFAULT_UPLOAD))
	print("[SHADOWTEST] driver=%s adapter=%s" % [
		RenderingServer.get_current_rendering_driver_name(),
		RenderingServer.get_video_adapter_name()])
	for gi in gis:
		for lt in types:
			for sh in shadows:
				_apply(str(gi), str(lt), str(sh) == "1")
				for _i in int(q.get("settle", "25")):
					await get_tree().process_frame
				var draws := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
				print("[SHADOWTEST] draws gi=%s light=%s shadow=%s = %d" % [gi, lt, sh, draws])
				var img: Image = await _capture()
				if img != null:
					await _upload("%s_%s_%s_sh%s" % [tag, gi, lt, sh], img)
					print("[SHADOWTEST] captured gi=%s light=%s shadow=%s" % [gi, lt, sh])
	get_tree().quit()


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


func _build() -> void:
	var root := get_tree().current_scene
	if root == null:
		root = Node3D.new()
		get_tree().root.add_child(root)

	var we := WorldEnvironment.new()
	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.background_color = Color(0.08, 0.09, 0.11)
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color(0.2, 0.22, 0.26)
	_env.ambient_light_energy = 0.25
	_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_env.sdfgi_enabled = false
	we.environment = _env
	root.add_child(we)

	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(30, 30)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.8, 0.8, 0.82)
	gm.roughness = 0.9
	ground.material_override = gm
	root.add_child(ground)

	# Character-like dynamic object on the floor (no anim): casts the comparison shadow.
	var body := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.45
	cap.height = 2.0
	body.mesh = cap
	body.position = Vector3(0, 1.0, 0)
	var cm := StandardMaterial3D.new()
	cm.albedo_color = Color(0.9, 0.45, 0.2)
	cm.roughness = 0.6
	body.material_override = cm
	root.add_child(body)

	# Directional "sun": low angle so the shadow stretches across the floor.
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, -30, 0)
	sun.light_energy = 1.6
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 60.0
	root.add_child(sun)
	_lights["directional"] = sun

	# Spot light above/behind the character.
	var spot := SpotLight3D.new()
	spot.position = Vector3(2.5, 6.0, 2.5)
	spot.look_at_from_position(spot.position, Vector3(0, 0.8, 0), Vector3.UP)
	spot.light_energy = 4.0
	spot.spot_range = 18.0
	spot.spot_angle = 38.0
	spot.shadow_enabled = true
	root.add_child(spot)
	_lights["spot"] = spot

	# Omni light to the side.
	var omni := OmniLight3D.new()
	omni.position = Vector3(-3.0, 4.0, 1.0)
	omni.light_energy = 3.0
	omni.omni_range = 16.0
	omni.shadow_enabled = true
	root.add_child(omni)
	_lights["omni"] = omni

	# Second spot light with its own shadow atlas cell, to catch backends that
	# clear the whole positional atlas on every shadow pass.
	var spot2 := SpotLight3D.new()
	spot2.position = Vector3(-3.5, 5.0, -2.0)
	spot2.look_at_from_position(spot2.position, Vector3(0, 0.8, 0), Vector3.UP)
	spot2.light_energy = 4.0
	spot2.spot_range = 18.0
	spot2.spot_angle = 38.0
	spot2.shadow_enabled = true
	root.add_child(spot2)
	_lights["spot2"] = spot2
	_lights["spots"] = spot2

	_camera = Camera3D.new()
	_camera.position = Vector3(7.5, 6.0, 9.5)
	_camera.look_at_from_position(_camera.position, Vector3(0, 0.6, 0), Vector3.UP)
	_camera.fov = 55.0
	root.add_child(_camera)
	_camera.make_current()

	_voxel = VoxelGI.new()
	_voxel.size = Vector3(20, 10, 20)
	_voxel.subdiv = 2
	_voxel.position = Vector3(0, 3.0, 0)
	_voxel.visible = false
	if ResourceLoader.exists("res://voxelgi_baked.res"):
		_voxel.data = load("res://voxelgi_baked.res")
	root.add_child(_voxel)


func _apply(p_gi: String, p_light: String, p_shadow: bool) -> void:
	_env.sdfgi_enabled = (p_gi == "sdfgi")
	if _voxel != null:
		_voxel.visible = (p_gi == "voxelgi")
	var visible_set := {}
	match p_light:
		"all":
			visible_set = {"directional": true, "spot": true, "spot2": true, "omni": true}
		"spots":
			visible_set = {"spot": true, "spot2": true}
		_:
			visible_set = {p_light: true}
	for key in _lights:
		var light: Light3D = _lights[key]
		if key == "spots":
			continue
		light.visible = visible_set.has(key)
		light.shadow_enabled = p_shadow


func _capture() -> Image:
	for _attempt in 120:
		var img: Image = get_viewport().get_texture().get_image()
		if img != null and img.get_width() > 0:
			return img
		await RenderingServer.frame_post_draw
	return null


func _upload(p_name: String, p_img: Image) -> void:
	var http := HTTPRequest.new()
	http.timeout = 60.0
	add_child(http)
	var url := "%s?name=%s" % [_upload_url, p_name]
	var body: String = Marshalls.raw_to_base64(p_img.save_png_to_buffer())
	var err := http.request(url, PackedStringArray(["Content-Type: text/plain"]), HTTPClient.METHOD_POST, body)
	if err == OK:
		await http.request_completed
	print("[SHADOWTEST] upload %s err=%s" % [p_name, error_string(err)])
	http.queue_free()


func _bake_voxelgi() -> void:
	await get_tree().process_frame
	_build()
	_voxel.visible = true
	_lights["directional"].visible = true
	_lights["spot"].visible = true
	_lights["omni"].visible = true
	for _i in 20:
		await get_tree().process_frame
	print("[SHADOWTEST] baking VoxelGI ...")
	_voxel.bake()
	for _i in 20:
		await RenderingServer.frame_post_draw
	var err := ResourceSaver.save(_voxel.data, "res://voxelgi_baked.res")
	print("[SHADOWTEST] voxelgi bake save err=%s" % error_string(err))

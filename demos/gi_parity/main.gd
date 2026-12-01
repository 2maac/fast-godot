extends Node3D
## Fast Godot 4.8 GI parity scene — deterministic, fully procedural test room.
##
## Everything is built from primitives (BoxMesh / CylinderMesh / SphereMesh +
## StandardMaterial3D) at startup, so there is no import step and the native
## Metal build and the WebGPU web build get byte-identical geometry, material
## parameters, light parameters and camera transforms.  The scene is static:
## nothing moves, no physics is simulated, no sky, no fog, no SSAO/SSIL/SSR,
## no glow — only GI changes between runs.
##
## GI modes (selected before the first frame):
##   sdfgi    : Environment.sdfgi_enabled = true (the parity target under test)
##   voxelgi  : VoxelGI baked once at startup (VoxelGI.bake()), then enabled.
##              This exercises the runtime/exported-project bake path.
##   lightmap : no GI at all; no LightmapGI data exists in this scene, so this
##              is a no-GI baseline that still has GI nodes present.
##   none     : no GI at all and no VoxelGI node in the tree — pristine baseline.
##
## Options are generic key=value pairs, read from
##   * native: OS.get_cmdline_user_args() (arguments after `--`), e.g.
##       Godot --path . -- --gi=voxelgi --frames=240 --tag=native
##   * web:    window.location.search, e.g.
##       index.html?gi=sdfgi&frames=240&quit=0&tag=web
##
## Supported keys:
##   gi=sdfgi|voxelgi|lightmap|none   frames=240      quit=1 (default native, 0 web)
##   tag=<name>                       size=1280x720   shot=1 (default native, 0 web)
##   sdfgi_cascades=4                 sdfgi_min_cell_size=0.25  sdfgi_energy=1.0
##   sdfgi_bounce_feedback=0.33       sdfgi_use_occlusion=1     sdfgi_read_sky_light=1
##   sdfgi_normal_bias=1.1            sdfgi_probe_bias=1.1      sdfgi_y_scale=2
##
## Machine-parsable output (one line per event, stable field names):
##   [PARITY] init  ...
##   [PARITY] voxelgi bake BEGIN/END ...
##   [PARITY] ready ...
##   [PARITY] frame=N gi=<mode> driver=<name> adapter=<name>   (every 60 frames)
##   [PARITY] shot  ...
##   [PARITY] final frame=N ...
##   [PARITY] quit  frame=N ...

# ---------------------------------------------------------------------------
# Room geometry (metres).  Interior is 16 x 6 x 16; walls are 0.2 m thick and
# deliberately thinner than one SDFGI cell (min_cell_size 0.25 m) so the classic
# "short SDF distance -> light leak / over-brightening" failure mode shows up.
# 0.25 m cells also make the 16 m room span ~64 of cascade 0's 128 voxels per
# axis, so the engine-side [GIPAR] per-slice dumps carry real signal.
# ---------------------------------------------------------------------------
const ROOM_SIZE := Vector3(16.0, 6.0, 16.0)
const WALL_THICKNESS := 0.2
const DOORWAY_WIDTH := 2.4
const DOORWAY_HEIGHT := 3.2

const DEFAULT_FRAMES := 240
const FRAME_PRINT_INTERVAL := 60

const GI_MODES := ["sdfgi", "voxelgi", "lightmap", "none"]

# Parsed options.
var opts: Dictionary = {}
var gi_mode: String = "sdfgi"
var frames: int = DEFAULT_FRAMES
var should_quit: bool = true
var do_shot: bool = true
var tag: String = "native"
## Which lights are active: all | sun | omni | emissive (default all). Used to
## isolate which light contributes to a GI/light-volume difference.
var lights_mode: String = "all"
var window_size: Vector2i = Vector2i(1280, 720)

# Runtime state.
var frame_index: int = 0
var finished: bool = false
var bake_ms: int = -1
var mesh_count: int = 0
var light_count: int = 0

# Node references (kept for the option overrides / mode switching).
var world_env: WorldEnvironment
var env: Environment
var camera: Camera3D
var sun: DirectionalLight3D
var omni_warm: OmniLight3D
var omni_cool: OmniLight3D
var voxel_gi: VoxelGI
## Baked VoxelGIData resource.  WebGPU cannot bake at runtime (mesh surface
## readback is asynchronous, so VoxelGI.bake() sees empty CPU mesh data), so the
## web comparison loads a resource baked natively instead.  Generate it with
##   ./run_native.sh voxelgi frames=2 force_bake=1 save_bake=1
var voxelgi_data_path := "res://voxelgi_baked.res"
## Optional second VoxelGI instance (different size/subdiv + its own bake) used to
## exercise multi-instance rendering on both drivers.
var voxelgi_data2_path := "res://voxelgi_baked2.res"
var voxelgi_probes := 1
var voxel_gi2: VoxelGI
var save_bake := false
var force_bake := false


func _ready() -> void:
	opts = _parse_options()
	_apply_options()
	_apply_window_size()
	_build_world()
	_apply_sdfgi_overrides()
	# GI selection happens here, before the first frame is rendered.
	_apply_gi_mode()
	_print_ready()


func _process(_delta: float) -> void:
	if finished:
		return
	frame_index += 1
	if frame_index == 1 or frame_index % FRAME_PRINT_INTERVAL == 0:
		_print_frame()
	if frame_index >= frames:
		_finish()


# ---------------------------------------------------------------------------
# Option parsing
# ---------------------------------------------------------------------------

func _parse_options() -> Dictionary:
	var raw: Array = []
	# Native: arguments after the `--` separator.
	for a in OS.get_cmdline_user_args():
		raw.append(a)
	# Web: query string, e.g. "?gi=sdfgi&frames=240&quit=0".
	if OS.has_feature("web"):
		for a in _web_query_pairs():
			raw.append(a)

	var parsed := {}
	for a_raw in raw:
		var a := str(a_raw).strip_edges()
		if a.is_empty():
			continue
		if a.begins_with("--"):
			a = a.substr(2)
		var eq := a.find("=")
		if eq <= 0:
			continue
		parsed[a.substr(0, eq)] = a.substr(eq + 1)
	return parsed


## Reads the web query string through the JavaScriptBridge singleton.  The
## singleton only exists in web builds, so this is looked up dynamically and
## returns an empty list on desktop.
func _web_query_pairs() -> PackedStringArray:
	var pairs := PackedStringArray()
	if not Engine.has_singleton("JavaScriptBridge"):
		return pairs
	var bridge: Object = Engine.get_singleton("JavaScriptBridge")
	if bridge == null:
		return pairs
	var search := ""
	var result: Variant = bridge.call("eval", "window.location.search", true)
	if result != null:
		search = str(result)
	if search.begins_with("?"):
		search = search.substr(1)
	for part in search.split("&", false):
		if not part.is_empty():
			pairs.append(part)
	return pairs


func _apply_options() -> void:
	gi_mode = _opt_str("gi", "sdfgi").to_lower()
	if not (gi_mode in GI_MODES):
		push_warning("Unknown gi=%s, falling back to sdfgi" % gi_mode)
		gi_mode = "sdfgi"

	frames = maxi(1, _opt_int("frames", DEFAULT_FRAMES))
	should_quit = _opt_bool("quit", not OS.has_feature("web"))
	do_shot = _opt_bool("shot", not OS.has_feature("web"))
	tag = _opt_str("tag", "web" if OS.has_feature("web") else "native")
	lights_mode = _opt_str("lights", "all").to_lower()
	voxelgi_data_path = _opt_str("voxelgi_data", "res://voxelgi_baked.res")
	voxelgi_data2_path = _opt_str("voxelgi_data2", "res://voxelgi_baked2.res")
	voxelgi_probes = _opt_int("voxelgi_probes", 1)
	save_bake = _opt_bool("save_bake", false)
	force_bake = _opt_bool("force_bake", false)
	if not (lights_mode in ["all", "sun", "omni", "emissive"]):
		push_warning("Unknown lights=%s, using all" % lights_mode)
		lights_mode = "all"

	var size_str := _opt_str("size", "1280x720")
	var wh := size_str.split("x")
	if wh.size() == 2 and wh[0].is_valid_int() and wh[1].is_valid_int():
		window_size = Vector2i(maxi(16, wh[0].to_int()), maxi(16, wh[1].to_int()))
	else:
		push_warning("Bad size=%s (expected WxH), keeping 1280x720" % size_str)


func _opt_str(key: String, default_value: String) -> String:
	if not opts.has(key):
		return default_value
	return str(opts[key])


func _opt_int(key: String, default_value: int) -> int:
	var s := _opt_str(key, str(default_value))
	if not s.is_valid_int():
		push_warning("Bad int option %s=%s, using %d" % [key, s, default_value])
		return default_value
	return s.to_int()


func _opt_float(key: String, default_value: float) -> float:
	var s := _opt_str(key, str(default_value))
	if not s.is_valid_float():
		push_warning("Bad float option %s=%s, using %f" % [key, s, default_value])
		return default_value
	return s.to_float()


func _opt_bool(key: String, default_value: bool) -> bool:
	var s := _opt_str(key, "1" if default_value else "0").to_lower()
	return s in ["1", "true", "yes", "on"]


## Native window size override.  On web the canvas size (set by cdp.mjs /
## the hosting page) defines the framebuffer, so leave it alone there.
func _apply_window_size() -> void:
	if OS.has_feature("web"):
		return
	var win := get_window()
	if win != null and win.size != window_size:
		win.size = window_size


# ---------------------------------------------------------------------------
# World construction (fully procedural; no imported assets)
# ---------------------------------------------------------------------------

func _build_world() -> void:
	world_env = WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	env = _build_environment()
	world_env.environment = env
	add_child(world_env)

	_build_room()
	_build_props()
	_build_lights()
	_build_camera()
	_build_voxel_gi()


func _build_environment() -> Environment:
	var e := Environment.new()

	# No sky on purpose: background is a flat dark colour so the only light in
	# the room comes from the lights/emissive panel + GI.  This also keeps SDFGI
	# sky-light sampling neutral (there is no sky radiance to read).
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.01, 0.012, 0.016)
	e.background_energy_multiplier = 1.0

	# No ambient or reflected light: all indirect light must come from the GI
	# solution under test, which is exactly what the parity dump compares.
	e.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	e.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED

	# Deliberately minimal post-processing (identical on both drivers).
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.tonemap_exposure = 1.0
	e.tonemap_white = 6.0
	e.ssao_enabled = false
	e.ssil_enabled = false
	e.ssr_enabled = false
	e.glow_enabled = false
	e.fog_enabled = false
	e.volumetric_fog_enabled = false

	# SDFGI configuration from the task; overridable per-run (see
	# _apply_sdfgi_overrides).  sdfgi_enabled itself is set by _apply_gi_mode.
	e.sdfgi_enabled = false
	e.sdfgi_cascades = 4
	e.sdfgi_min_cell_size = 0.25
	e.sdfgi_energy = 1.0
	e.sdfgi_bounce_feedback = 0.33
	e.sdfgi_use_occlusion = true
	e.sdfgi_read_sky_light = true
	e.sdfgi_normal_bias = 1.1
	e.sdfgi_probe_bias = 1.1
	e.sdfgi_y_scale = Environment.SDFGI_Y_SCALE_100_PERCENT
	return e


## Applies any sdfgi_* key=value overrides on top of the defaults above.  The
## lead can isolate individual variables with e.g. sdfgi_bounce_feedback=0.
func _apply_sdfgi_overrides() -> void:
	env.sdfgi_cascades = clampi(_opt_int("sdfgi_cascades", env.sdfgi_cascades), 1, 8)
	env.sdfgi_min_cell_size = clampf(_opt_float("sdfgi_min_cell_size", env.sdfgi_min_cell_size), 0.01, 64.0)
	env.sdfgi_energy = maxf(0.0, _opt_float("sdfgi_energy", env.sdfgi_energy))
	env.sdfgi_bounce_feedback = clampf(_opt_float("sdfgi_bounce_feedback", env.sdfgi_bounce_feedback), 0.0, 1.99)
	env.sdfgi_use_occlusion = _opt_bool("sdfgi_use_occlusion", env.sdfgi_use_occlusion)
	env.sdfgi_read_sky_light = _opt_bool("sdfgi_read_sky_light", env.sdfgi_read_sky_light)
	env.sdfgi_normal_bias = _opt_float("sdfgi_normal_bias", env.sdfgi_normal_bias)
	env.sdfgi_probe_bias = _opt_float("sdfgi_probe_bias", env.sdfgi_probe_bias)
	env.sdfgi_y_scale = clampi(_opt_int("sdfgi_y_scale", int(env.sdfgi_y_scale)), 0, 2)


func _build_room() -> void:
	var floor_mat := _make_material(Color(0.44, 0.40, 0.34), 1.0)          # warm grey
	var ceiling_mat := _make_material(Color(0.72, 0.72, 0.70), 1.0)        # neutral
	var wall_red := _make_material(Color(0.62, 0.10, 0.08), 1.0)           # -X wall
	var wall_orange := _make_material(Color(0.68, 0.34, 0.07), 1.0)        # +X wall
	var wall_blue := _make_material(Color(0.08, 0.12, 0.60), 1.0)          # -Z wall
	var wall_green := _make_material(Color(0.09, 0.50, 0.13), 1.0)         # +Z wall

	var t := WALL_THICKNESS
	var half_w := ROOM_SIZE.x * 0.5
	var half_d := ROOM_SIZE.z * 0.5

	# Floor / ceiling (extend under the walls so the box is sealed).
	_add_box("Floor", Vector3(ROOM_SIZE.x + 2.0 * t, t, ROOM_SIZE.z + 2.0 * t),
			Vector3(0.0, -t * 0.5, 0.0), floor_mat)
	_add_box("Ceiling", Vector3(ROOM_SIZE.x + 2.0 * t, t, ROOM_SIZE.z + 2.0 * t),
			Vector3(0.0, ROOM_SIZE.y + t * 0.5, 0.0), ceiling_mat)

	# -X, -Z, +Z walls are solid.  The +X wall has a doorway so the directional
	# light can reach the interior and cast visible shafts/occlusion.
	_add_box("-X wall", Vector3(t, ROOM_SIZE.y, ROOM_SIZE.z),
			Vector3(-half_w - t * 0.5, ROOM_SIZE.y * 0.5, 0.0), wall_red)
	_add_box("-Z wall", Vector3(ROOM_SIZE.x + 2.0 * t, ROOM_SIZE.y, t),
			Vector3(0.0, ROOM_SIZE.y * 0.5, -half_d - t * 0.5), wall_blue)
	_add_box("+Z wall", Vector3(ROOM_SIZE.x + 2.0 * t, ROOM_SIZE.y, t),
			Vector3(0.0, ROOM_SIZE.y * 0.5, half_d + t * 0.5), wall_green)

	# +X wall split around a centred doorway (doorway is 2.4 x 3.2 m).
	var side_len := (ROOM_SIZE.z - DOORWAY_WIDTH) * 0.5
	var side_z := DOORWAY_WIDTH * 0.5 + side_len * 0.5
	_add_box("+X wall front", Vector3(t, ROOM_SIZE.y, side_len),
			Vector3(half_w + t * 0.5, ROOM_SIZE.y * 0.5, side_z), wall_orange)
	_add_box("+X wall back", Vector3(t, ROOM_SIZE.y, side_len),
			Vector3(half_w + t * 0.5, ROOM_SIZE.y * 0.5, -side_z), wall_orange)
	var lintel_height := ROOM_SIZE.y - DOORWAY_HEIGHT
	_add_box("+X wall lintel", Vector3(t, lintel_height, DOORWAY_WIDTH),
			Vector3(half_w + t * 0.5, DOORWAY_HEIGHT + lintel_height * 0.5, 0.0), wall_orange)


func _build_props() -> void:
	var white := _make_material(Color(0.86, 0.86, 0.84), 1.0)
	var black := _make_material(Color(0.03, 0.03, 0.03), 1.0)
	var blue := _make_material(Color(0.10, 0.22, 0.78), 1.0)
	var bronze := _make_material(Color(0.55, 0.38, 0.16), 1.0)

	# Interior blockers, all in the sun shaft / camera view: different albedos
	# make SDFGI colour bleeding and occlusion leaks easy to see.
	_add_box("Box white", Vector3(1.2, 1.2, 1.2), Vector3(-3.0, 0.6, 2.0), white)
	_add_box("Box black", Vector3(1.0, 0.6, 1.4), Vector3(3.6, 0.3, 0.0), black)
	_add_box("Box blue", Vector3(0.8, 2.4, 0.8), Vector3(0.5, 1.2, -3.5), blue)

	# Pedestal + sphere for a curved occluder.
	var pedestal := CylinderMesh.new()
	pedestal.top_radius = 0.45
	pedestal.bottom_radius = 0.55
	pedestal.height = 1.2
	pedestal.radial_segments = 24
	pedestal.rings = 4
	_add_mesh_instance("Pedestal", pedestal, Vector3(-2.5, 0.6, -4.5), bronze)

	var sphere := SphereMesh.new()
	sphere.radius = 0.55
	sphere.height = 1.1
	sphere.radial_segments = 32
	sphere.rings = 16
	_add_mesh_instance("Sphere", sphere, Vector3(-2.5, 1.75, -4.5), white)

	# Emissive ceiling strip: contributes to SDFGI/VoxelGI light injection and
	# gives the room a high-intensity local emitter to compare bounces on.
	var emissive := StandardMaterial3D.new()
	emissive.albedo_color = Color(0.05, 0.05, 0.05)
	emissive.metallic = 0.0
	emissive.roughness = 1.0
	emissive.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	emissive.emission_enabled = true
	emissive.emission = Color(1.0, 0.90, 0.72)
	emissive.emission_energy_multiplier = 4.0
	_add_box("Emissive panel", Vector3(4.0, 0.08, 2.0),
			Vector3(0.0, ROOM_SIZE.y - 0.04, 0.0), emissive)

func _build_lights() -> void:
	# Directional "sun" outside the room, angled through the +X doorway so the
	# interior gets a hard shaft plus box shadows (shadow bias/generation is a
	# shared, non-GI variable; keep it identical on both drivers).
	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-35.0, 90.0, 0.0)
	sun.light_color = Color(1.0, 0.95, 0.86)
	sun.light_energy = 4.0
	sun.shadow_enabled = true
	sun.shadow_bias = 0.03
	sun.shadow_normal_bias = 1.0
	sun.directional_shadow_max_distance = 80.0
	if lights_mode in ["all", "sun"]:
		add_child(sun)
		light_count += 1

	# Warm shadowless omni near the ceiling and a cool fill in the far corner.
	# Omni shadows are off on purpose: they add a second shadow-format variable
	# that is unrelated to the GI-parity question this scene exists for.
	omni_warm = OmniLight3D.new()
	omni_warm.name = "OmniWarm"
	omni_warm.position = Vector3(0.0, 5.0, 2.5)
	omni_warm.light_color = Color(1.0, 0.72, 0.42)
	omni_warm.light_energy = 4.0
	omni_warm.omni_range = 14.0
	omni_warm.omni_attenuation = 1.0
	omni_warm.shadow_enabled = false
	if lights_mode in ["all", "omni"]:
		add_child(omni_warm)
		light_count += 1

	omni_cool = OmniLight3D.new()
	omni_cool.name = "OmniCool"
	omni_cool.position = Vector3(-5.0, 3.0, -5.0)
	omni_cool.light_color = Color(0.35, 0.55, 1.0)
	omni_cool.light_energy = 3.0
	omni_cool.omni_range = 12.0
	omni_cool.omni_attenuation = 1.0
	omni_cool.shadow_enabled = false
	if lights_mode in ["all", "omni"]:
		add_child(omni_cool)
		light_count += 1



func _build_camera() -> void:
	camera = Camera3D.new()
	camera.name = "Camera"
	camera.position = Vector3(7.0, 2.6, 0.0)
	camera.fov = 70.0
	camera.near = 0.05
	camera.far = 100.0
	add_child(camera)
	camera.look_at(Vector3(-3.0, 1.4, 0.0))
	camera.current = true


func _build_voxel_gi() -> void:
	# One VoxelGI covering the room interior, hidden (= disabled) until its
	# mode is selected.  A VoxelGIData resource is attached up-front; bake()
	# allocates it.  VoxelGI has no `enabled` property in 4.8 — hiding the node
	# is the documented way to disable it, and GI is only applied when visible.
	voxel_gi = VoxelGI.new()
	voxel_gi.name = "VoxelGI"
	voxel_gi.size = ROOM_SIZE
	voxel_gi.subdiv = VoxelGI.SUBDIV_128
	voxel_gi.position = Vector3(0.0, ROOM_SIZE.y * 0.5, 0.0)
	voxel_gi.data = VoxelGIData.new()
	voxel_gi.visible = false
	add_child(voxel_gi)

	if voxelgi_probes >= 2:
		# A second, independently baked probe (smaller volume, coarser subdiv) so a
		# renderer that collapses the instance array to element 0 renders visibly
		# different light from the real second probe.
		voxel_gi2 = VoxelGI.new()
		voxel_gi2.name = "VoxelGI2"
		voxel_gi2.size = Vector3(7.0, 5.0, 7.0)
		voxel_gi2.subdiv = VoxelGI.SUBDIV_64
		voxel_gi2.position = Vector3(3.0, 2.5, -3.0)
		voxel_gi2.data = VoxelGIData.new()
		voxel_gi2.visible = false
		add_child(voxel_gi2)


func _add_box(node_name: String, size: Vector3, pos: Vector3, material: StandardMaterial3D) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _add_mesh_instance(node_name, mesh, pos, material)


func _add_mesh_instance(node_name: String, mesh: Mesh, pos: Vector3, material: StandardMaterial3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = material
	mi.position = pos
	mi.gi_mode = GeometryInstance3D.GI_MODE_STATIC
	add_child(mi)
	mesh_count += 1
	return mi


func _make_material(albedo: Color, roughness: float) -> StandardMaterial3D:
	# Pure diffuse (no specular) so both drivers face the same BSDF: albedo-only
	# surfaces are what SDFGI/VoxelGI bounce, and specular BRDF differences
	# would only add noise to the comparison.
	var m := StandardMaterial3D.new()
	m.albedo_color = albedo
	m.metallic = 0.0
	m.roughness = roughness
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	return m


# ---------------------------------------------------------------------------
# GI mode selection
# ---------------------------------------------------------------------------

func _apply_gi_mode() -> void:
	env.sdfgi_enabled = false
	if is_instance_valid(voxel_gi):
		voxel_gi.visible = false
	if is_instance_valid(voxel_gi2):
		voxel_gi2.visible = false

	match gi_mode:
		"sdfgi":
			env.sdfgi_enabled = true
		"voxelgi":
			_bake_voxelgi_now()
		"lightmap":
			# No LightmapGI data is supplied anywhere in this project: the mode
			# is the no-GI baseline.  Drop the empty VoxelGIData so there is no
			# chance of a stray probe.
			if is_instance_valid(voxel_gi):
				voxel_gi.data = null
		"none":
			if is_instance_valid(voxel_gi):
				remove_child(voxel_gi)
				voxel_gi.free()
				voxel_gi = null


## Synchronous CPU bake (~1-4 s for this room at subdiv 128).  Called from
## _ready(), i.e. before the first frame, so the first rendered frame already
## has GI.  Prints BEFORE/AFTER markers with wall-clock timings.
func _bake_voxelgi_now() -> void:
	# Prefer a pre-baked resource when present: WebGPU cannot run VoxelGI.bake() at
	# runtime because MeshStorage::mesh_get_surface() reads vertex data back from the
	# GPU, which is asynchronous on WebGPU (the readback returns empty on the first
	# call).  Baking natively and shipping the .res exercises the same VoxelGI
	# rendering pipeline on both drivers.
	if not force_bake and ResourceLoader.exists(voxelgi_data_path):
		var baked: VoxelGIData = load(voxelgi_data_path)
		if baked != null:
			voxel_gi.data = baked
			voxel_gi.visible = true
			bake_ms = 0
			print("[PARITY] voxelgi loaded baked resource path=%s bounds=%s octree_size=%s" % [
				voxelgi_data_path, str(baked.get_bounds()), str(baked.get_octree_size())])
			if voxelgi_probes >= 2 and is_instance_valid(voxel_gi2) and ResourceLoader.exists(voxelgi_data2_path):
				var baked2: VoxelGIData = load(voxelgi_data2_path)
				if baked2 != null:
					voxel_gi2.data = baked2
					voxel_gi2.visible = true
					print("[PARITY] voxelgi2 loaded baked resource path=%s bounds=%s octree_size=%s" % [
						voxelgi_data2_path, str(baked2.get_bounds()), str(baked2.get_octree_size())])
			return

	if OS.has_feature("web"):
		# Avoid the hard failure/crash of a runtime bake on WebGPU; keep the probe
		# disabled and report clearly.
		push_error("VoxelGI runtime bake is unsupported on WebGPU (async mesh readback); provide %s" % voxelgi_data_path)
		voxel_gi.visible = false
		return

	var t0 := Time.get_ticks_msec()
	print("[PARITY] voxelgi bake BEGIN t_ms=%d size=%s subdiv=%d" % [
		t0, str(voxel_gi.size), int(voxel_gi.subdiv)])

	voxel_gi.bake()

	bake_ms = Time.get_ticks_msec() - t0
	var data: VoxelGIData = voxel_gi.get_probe_data() if is_instance_valid(voxel_gi) else null
	var ok := data != null
	var bounds := AABB()
	var octree_size := Vector3.ZERO
	if ok:
		bounds = data.get_bounds()
		octree_size = data.get_octree_size()
	# Only enable the probe when the bake actually produced data.
	voxel_gi.visible = ok
	print("[PARITY] voxelgi bake END t_ms=%d duration_ms=%d ok=%s bounds=%s octree_size=%s" % [
		Time.get_ticks_msec(), bake_ms, str(ok), str(bounds), str(octree_size)])
	if ok and save_bake:
		var err := ResourceSaver.save(data, voxelgi_data_path)
		print("[PARITY] voxelgi saved baked resource path=%s err=%d" % [voxelgi_data_path, err])

	if voxelgi_probes >= 2 and is_instance_valid(voxel_gi2):
		if force_bake:
			var t1 := Time.get_ticks_msec()
			voxel_gi2.bake()
			var data2: VoxelGIData = voxel_gi2.get_probe_data()
			var ok2 := data2 != null
			voxel_gi2.visible = ok2
			print("[PARITY] voxelgi2 bake END t_ms=%d duration_ms=%d ok=%s octree_size=%s" % [
				Time.get_ticks_msec(), Time.get_ticks_msec() - t1, str(ok2),
				str(data2.get_octree_size()) if ok2 else "n/a"])
			if ok2 and save_bake:
				var err2 := ResourceSaver.save(data2, voxelgi_data2_path)
				print("[PARITY] voxelgi2 saved baked resource path=%s err=%d" % [voxelgi_data2_path, err2])
		elif ResourceLoader.exists(voxelgi_data2_path):
			var baked2: VoxelGIData = load(voxelgi_data2_path)
			if baked2 != null:
				voxel_gi2.data = baked2
				voxel_gi2.visible = true
				print("[PARITY] voxelgi2 loaded baked resource path=%s bounds=%s octree_size=%s" % [
					voxelgi_data2_path, str(baked2.get_bounds()), str(baked2.get_octree_size())])


# ---------------------------------------------------------------------------
# Reporting
# ---------------------------------------------------------------------------

func _driver_name() -> String:
	return RenderingServer.get_current_rendering_driver_name()


func _adapter_name() -> String:
	return RenderingServer.get_video_adapter_name()


func _current_rendering_method() -> String:
	return RenderingServer.get_current_rendering_method()


func _print_ready() -> void:
	var viewport := get_viewport()
	var vp_size := Vector2i(1, 1)
	if viewport != null:
		vp_size = Vector2i(viewport.get_visible_rect().size)
	print("[PARITY] init driver=%s method=%s adapter=%s vendor=%s" % [
		_driver_name(), _current_rendering_method(), _adapter_name(),
		RenderingServer.get_video_adapter_vendor()])
	print("[PARITY] ready gi=%s frames=%d quit=%d tag=%s viewport=%dx%d meshes=%d lights=%d lights_mode=%s scene_digest=%s voxelgi_baked=%s bake_ms=%d" % [
		gi_mode, frames, int(should_quit), tag, vp_size.x, vp_size.y, mesh_count, light_count, lights_mode,
		_scene_digest(), str(is_instance_valid(voxel_gi) and voxel_gi.visible), bake_ms])
	if env.sdfgi_enabled:
		print("[PARITY] sdfgi cascades=%d min_cell_size=%.3f energy=%.3f bounce_feedback=%.3f occlusion=%d read_sky_light=%d normal_bias=%.3f probe_bias=%.3f y_scale=%d" % [
			env.sdfgi_cascades, env.sdfgi_min_cell_size, env.sdfgi_energy,
			env.sdfgi_bounce_feedback, int(env.sdfgi_use_occlusion),
			int(env.sdfgi_read_sky_light), env.sdfgi_normal_bias,
			env.sdfgi_probe_bias, int(env.sdfgi_y_scale)])


func _print_frame() -> void:
	print("[PARITY] frame=%d gi=%s driver=%s adapter=%s" % [
		frame_index, gi_mode, _driver_name(), _adapter_name()])


func _finish() -> void:
	if finished:
		return
	finished = true
	if do_shot:
		_save_shot()
	print("[PARITY] final frame=%d gi=%s driver=%s adapter=%s" % [
		frame_index, gi_mode, _driver_name(), _adapter_name()])
	if should_quit:
		print("[PARITY] quit frame=%d gi=%s" % [frame_index, gi_mode])
		get_tree().quit(0)


## Optional eyeball check only — the engine-side [GIPAR] readbacks are the
## primary comparison.  Captures the last rendered frame (the one before the
## quit request) into user://.
func _save_shot() -> void:
	var viewport := get_viewport()
	if viewport == null:
		print("[PARITY] shot skipped reason=no_viewport")
		return
	var image := viewport.get_texture().get_image()
	if image == null or image.is_empty():
		print("[PARITY] shot skipped reason=empty_image")
		return
	var file := "user://parity_%s_%s.png" % [gi_mode, tag]
	var err := image.save_png(file)
	print("[PARITY] shot file=%s err=%d size=%dx%d" % [
		ProjectSettings.globalize_path(file), err, image.get_width(), image.get_height()])


## Stable digest of the procedural scene so native and web logs prove they ran
## the same geometry/materials/lights (cheap, order-dependent on purpose).
func _scene_digest() -> String:
	var parts := PackedStringArray()
	for child in get_children():
		if child is MeshInstance3D:
			var mi := child as MeshInstance3D
			var mesh_size := Vector3.ZERO
			if mi.mesh != null:
				mesh_size = mi.mesh.get_aabb().size
			parts.append("%s|%s|%s|%s" % [mi.name, str(mi.position), str(mesh_size), _material_key(mi.material_override)])
		elif child is Light3D:
			var light := child as Light3D
			parts.append("%s|%s|%.3f|%s" % [light.name, str(light.rotation), light.light_energy, str(light.light_color)])
		elif child is Camera3D:
			var cam := child as Camera3D
			parts.append("%s|%s|%.1f" % [cam.name, str(cam.position), cam.fov])
	return "|".join(parts).md5_text()


func _material_key(material: Material) -> String:
	var m := material as StandardMaterial3D
	if m == null:
		return "null"
	return "%s|%s|%.2f|%d" % [
		str(m.albedo_color), str(m.emission), m.emission_energy_multiplier, int(m.emission_enabled)]

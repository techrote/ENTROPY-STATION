@tool
extends RefCounted
## Drives the shipped dock controls; used in runtime and real EditorPlugin qualification.
var checks: int = 0
var failures: Array[String] = []
var captures: Array[Dictionary] = []
var observations: Dictionary = {}
var output: String
var dock: Control
var tree: SceneTree

func check(value: bool, label: String, detail: Variant = null) -> void:
	checks += 1
	if not value:
		failures.append(label)
		push_error("FOUNDRY DOCK: " + label + " " + str(detail))

func settle(frames: int = 5) -> void:
	for index in frames:
		await tree.process_frame
		if Engine.is_editor_hint():
			# An idle editor does not promise another frame_post_draw signal.
			# Request a real draw for deterministic GPU readback; do not wait
			# indefinitely for unrelated user input to wake its render loop.
			RenderingServer.force_draw(false)
		else:
			await RenderingServer.frame_post_draw

func select(view: String) -> void:
	var selector := dock.find_child("MapView", true, false) as OptionButton
	check(selector != null, "actual map OptionButton is available")
	if selector == null:
		return
	for index in selector.item_count:
		if str(selector.get_item_metadata(index)) == view:
			selector.select(index)
			selector.item_selected.emit(index)
			return
	check(false, "requested actual map option exists: " + view)

func press(name: String) -> void:
	var button := dock.find_child(name, true, false) as Button
	check(button != null, "actual button is available: " + name)
	if button != null:
		button.pressed.emit()

func capture(name: String, viewport: Viewport = null) -> Dictionary:
	progress("capture_begin:" + name)
	await settle()
	if viewport == null:
		viewport = dock._viewport
	var image: Image = viewport.get_texture().get_image()
	check(image != null and not image.is_empty(), "actual viewport pixels: " + name)
	if image == null or image.is_empty():
		return {}
	image.convert(Image.FORMAT_RGBA8)
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(image.get_data())
	var hash: String = digest.finish().hex_encode()
	check(image.save_png(output.path_join(name + ".png")) == OK, "save exact viewport image: " + name)
	captures.append({"file":name+".png", "width":image.get_width(), "height":image.get_height(),
		"decoded_rgba8_sha256":hash, "editor_hint":Engine.is_editor_hint()})
	progress("capture_complete:" + name)
	return {"image":image, "sha256":hash}

func progress(phase: String) -> void:
	var state := {"phase":phase, "checks":checks, "failures":failures, "ticks_msec":Time.get_ticks_msec(),
		"editor_hint":Engine.is_editor_hint(), "editor_draw_policy":"explicit RenderingServer.force_draw(false) after process_frame"}
	var file := FileAccess.open(output.path_join("progress.json"),FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(state,"  ")+"\n")
	print("ES_FOUNDRY_DOCK_PHASE="+JSON.stringify(state))

func difference(a: Dictionary, b: Dictionary) -> Dictionary:
	if a.is_empty() or b.is_empty():
		return {"mean_abs_rgb":-1.0, "changed":-1}
	var first: Image = a.image
	var second: Image = b.image
	check(first.get_size() == second.get_size(), "comparison viewport sizes agree")
	var samples: int = 0
	var changed: int = 0
	var total: float = 0.0
	for y in range(4, first.get_height()-4, 3):
		for x in range(4, first.get_width()-4, 3):
			var ca: Color = first.get_pixel(x,y)
			var cb: Color = second.get_pixel(x,y)
			var delta: float = (absf(ca.r-cb.r)+absf(ca.g-cb.g)+absf(ca.b-cb.b))/3.0
			total += delta
			changed += 1 if delta > 0.0 else 0
			samples += 1
	return {"mean_abs_rgb":total/maxi(samples,1), "samples":samples, "changed":changed, "stride_px":3}

func prepare(target: Control, output_path: String) -> void:
	dock = target
	tree = dock.get_tree()
	output = output_path
	DirAccess.make_dir_recursive_absolute(output)
	observations["editor_hint"] = Engine.is_editor_hint()
	observations["initial_state"] = dock.get_preview_state()
	dock._path.text = "res://content/architecture/ossuary_conduit/environment.json"

func run(target: Control, output_path: String) -> Dictionary:
	prepare(target, output_path)
	check(DisplayServer.get_name() != "headless", "real display renderer is active")
	press("ValidatePreview")
	await settle()
	check(bool(dock._current_report.get("ok",false)), "actual valid-load control accepts authored pack")
	check(is_instance_valid(dock._renderer), "actual compositor instance constructed")
	if not is_instance_valid(dock._renderer):
		return report("dock")
	var stats: Dictionary = dock._renderer.call("get_statistics")
	check(stats.get("environment_id") == "es:ossuary_conduit", "actual authored environment is loaded")
	check(stats.get("layer_count",0) == 5, "all five authored layers are present")
	if stats.get("layer_count",0) != 5:
		return report("dock")
	var presentation: Environment = dock._preview_environment
	check(presentation.tonemap_mode == Environment.TONE_MAPPER_FILMIC, "ordinary dock begins with Filmic")
	var initial_lit: Dictionary = await capture("01-lit-initial")
	var world: WorldEnvironment
	for child in dock._stage.get_children():
		if child is WorldEnvironment:
			world = child
	check(world != null, "actual dock WorldEnvironment is present")
	if world == null:
		return report("dock")
	# Independent reference: fresh neutral Environment, no addon policy involved.
	var neutral := Environment.new()
	neutral.background_mode = Environment.BG_COLOR
	neutral.background_color = Color.BLACK
	neutral.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	neutral.tonemap_exposure = 1.0
	neutral.glow_enabled = false
	neutral.fog_enabled = false
	neutral.volumetric_fog_enabled = false
	neutral.adjustment_enabled = false
	world.environment = neutral
	dock._renderer.call("set_debug_view","normal")
	var normal_reference: Dictionary = await capture("02-normal-neutral-reference")
	dock._renderer.call("set_debug_view","depth")
	var depth_reference: Dictionary = await capture("03-depth-neutral-reference")
	# Preserve the exact former behavior: direct renderer map under ordinary Filmic.
	world.environment = presentation
	dock._renderer.call("set_debug_view","normal")
	var normal_adverse: Dictionary = await capture("04-normal-former-filmic")
	dock._renderer.call("set_debug_view","depth")
	var depth_adverse: Dictionary = await capture("05-depth-former-filmic")
	observations["normal_former_vs_neutral"] = difference(normal_reference,normal_adverse)
	observations["depth_former_vs_neutral"] = difference(depth_reference,depth_adverse)
	check(observations.normal_former_vs_neutral.mean_abs_rgb > 0.005, "former Filmic path measurably corrupts normal display")
	check(observations.depth_former_vs_neutral.mean_abs_rgb > 0.005, "former Filmic path measurably corrupts depth display")
	select("normal")
	var normal_actual: Dictionary = await capture("06-normal-actual-control")
	check(normal_actual.get("sha256") == normal_reference.get("sha256"), "normal control pixels exactly match independent neutral reference")
	observations["normal_reference_vs_control"] = difference(normal_reference,normal_actual)
	check(dock.get_preview_state().active and presentation.tonemap_mode == Environment.TONE_MAPPER_LINEAR, "normal control activates neutral display")
	select("depth")
	var depth_actual: Dictionary = await capture("07-depth-actual-control")
	check(depth_actual.get("sha256") == depth_reference.get("sha256"), "depth control pixels exactly match independent neutral reference")
	observations["depth_reference_vs_control"] = difference(depth_reference,depth_actual)
	check("declared range" in dock._inspection_note.text, "depth label explains independent normalized layer ranges")
	select("normal")
	press("ValidatePreview")
	await settle()
	var reloaded: Dictionary = await capture("08-normal-valid-reload")
	check(dock.get_preview_state().view == "normal" and dock._renderer.call("get_statistics").debug_view == "normal", "valid reload preserves selected normal view")
	check(reloaded.get("sha256") == normal_reference.get("sha256"), "valid reload retains neutral normal pixels")
	var generation: int = int(dock._renderer.call("get_statistics").generation)
	dock._path.text = "res://../outside.json"
	press("ValidatePreview")
	var rejected: Dictionary = await capture("09-normal-invalid-retained")
	check(not bool(dock._current_report.get("ok",true)), "actual invalid-load control rejects unsafe manifest")
	check("Previous preview retained" in dock._status.text, "invalid rejection explains retained preview")
	check(dock.get_preview_state().view == "normal" and dock._renderer.call("get_statistics").debug_view == "normal", "invalid rejection preserves selected normal view")
	check(int(dock._renderer.call("get_statistics").generation) == generation, "invalid rejection does not publish a generation")
	check(rejected.get("sha256") == normal_reference.get("sha256"), "invalid rejection preserves exact viewport pixels")
	select("emissive")
	check("current multiplier" in dock._inspection_note.text and "clip" in dock._inspection_note.text, "emission label states scaled and clipped display limits")
	select("lit")
	var restored: Dictionary = await capture("10-lit-restored")
	check(not dock.get_preview_state().active, "return to Lit exits inspection policy")
	check(presentation.tonemap_mode == Environment.TONE_MAPPER_FILMIC and is_equal_approx(presentation.tonemap_exposure,1.0), "return to Lit restores ordinary tone map and exposure")
	check(restored.get("sha256") == initial_lit.get("sha256"), "return to Lit restores original pixels")
	select("depth")
	press("ClearPreview")
	await settle()
	stats = dock._renderer.call("get_statistics")
	check(int(stats.layer_count) == 0 and int(stats.unique_textures) == 0, "actual Clear retires layer and texture references")
	check(dock.get_preview_state().view == "depth", "Clear retains selected map choice for next valid pack")
	dock._path.text = "res://content/architecture/ossuary_conduit/environment.json"
	press("ValidatePreview")
	var after_clear: Dictionary = await capture("11-depth-reload-after-clear")
	check(after_clear.get("sha256") == depth_reference.get("sha256"), "reload after Clear restores the chosen neutral depth view")
	check("Depth composite" in dock._inspection_note.text, "actual depth note remains visible")
	observations["final_state"] = dock.get_preview_state()
	await capture("12-actual-dock-controls",dock.get_viewport())
	return report("dock")

func run_standalone(target: Control, output_path: String) -> Dictionary:
	prepare(target,output_path)
	check(not ResourceLoader.exists("res://presentation/layered/layered_environment.gd"), "standalone project physically lacks compositor")
	select("normal")
	press("ValidatePreview")
	await settle()
	check(bool(dock._current_report.get("ok",false)), "standalone actual validation accepts genuine assets")
	check(not is_instance_valid(dock._renderer), "standalone does not invent a renderer")
	check("Integrate the layered compositor" in dock._status.text, "standalone explains optional compositor")
	check(dock.get_preview_state().view == "normal", "standalone retains selected map choice")
	dock._path.text = "res://../outside.json"
	press("ValidatePreview")
	check(not bool(dock._current_report.get("ok",true)), "standalone rejects unsafe input")
	check(dock.get_preview_state().view == "normal", "standalone rejection retains view")
	press("ClearPreview")
	check(dock.get_preview_state().view == "normal", "standalone Clear remains usable")
	observations["final_state"] = dock.get_preview_state()
	await capture("standalone-actual-editor-dock",dock.get_viewport())
	return report("standalone")


func run_scroll(target: Control, output_path: String) -> Dictionary:
	prepare(target,output_path)
	check(Engine.is_editor_hint(), "scroll accessibility runs in actual editor")
	var wrapper := dock.get_parent() as ScrollContainer
	check(wrapper != null, "actual plugin wraps real Dock child in ScrollContainer")
	if wrapper == null:
		return report("editor-scroll")
	check(wrapper.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED, "horizontal scrolling is disabled")
	check(wrapper.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_AUTO, "vertical scrolling is available on overflow")
	press("ValidatePreview")
	await settle()
	check(bool(dock._current_report.get("ok",false)) and is_instance_valid(dock._renderer), "wrapped actual valid-load control creates preview")
	if not is_instance_valid(dock._renderer):
		return report("editor-scroll")
	check(int(dock._renderer.call("get_statistics").layer_count) == 5, "wrapped dock loads all authored layers")
	select("depth")
	check(dock.get_preview_state().active and dock._preview_environment.tonemap_mode == Environment.TONE_MAPPER_LINEAR, "wrapped map selector retains qualified neutral policy")
	check("declared range" in dock._inspection_note.text, "wrapped depth limitations remain visible")
	wrapper.scroll_vertical = 0
	await capture("scroll-01-map-controls",dock.get_viewport())
	await capture("scroll-02-depth-preview")
	var scrollbar: VScrollBar = wrapper.get_v_scroll_bar()
	check(scrollbar.max_value > scrollbar.page, "actual content exceeds available dock height")
	scrollbar.value = scrollbar.max_value
	await settle()
	check(wrapper.scroll_vertical > 0, "actual vertical scrollbar reaches lower controls")
	var visible_rect: Rect2 = wrapper.get_global_rect()
	var report_rect: Rect2 = dock._report.get_global_rect()
	var layer_rows: Array[Node] = dock._layer_box.get_children()
	check(layer_rows.size() >= 6, "all layer rows and show-all control exist")
	var last_layer: Control = layer_rows[layer_rows.size()-2] as Control
	var layer_rect: Rect2 = last_layer.get_global_rect()
	check(visible_rect.encloses(report_rect), "complete validation report is reachable in visible dock")
	check(visible_rect.encloses(layer_rect), "last layer control is reachable in visible dock")
	var content_right: float = scrollbar.get_global_rect().position.x
	check(report_rect.position.x >= visible_rect.position.x and report_rect.end.x <= content_right + 1.0, "report has no horizontal clipping or scrollbar overlap")
	check(layer_rect.position.x >= visible_rect.position.x and layer_rect.end.x <= content_right + 1.0, "last layer has no horizontal clipping or scrollbar overlap")
	var checkbox := last_layer.get_child(0) as CheckBox
	check(checkbox != null and "foreground" in checkbox.text, "reachable last row is the authored foreground control")
	if checkbox != null:
		checkbox.button_pressed = false
		check(int(dock._renderer.call("get_statistics").visible_layers) == 4, "reachable actual last-layer toggle hides foreground")
		checkbox.button_pressed = true
		check(int(dock._renderer.call("get_statistics").visible_layers) == 5, "reachable actual last-layer toggle restores foreground")
	observations["scroll_layout"] = {"wrapper":str(visible_rect), "report":str(report_rect),
		"last_layer":str(layer_rect), "scroll_vertical":wrapper.scroll_vertical,
		"scroll_max":scrollbar.max_value, "scroll_page":scrollbar.page}
	await capture("scroll-03-last-layer-and-report",dock.get_viewport())
	select("lit")
	check(dock._preview_environment.tonemap_mode == Environment.TONE_MAPPER_FILMIC, "wrapped return to Lit retains qualified presentation restore")
	return report("editor-scroll")

func report(mode: String) -> Dictionary:
	return {"suite":"foundry-authoring-dock", "mode":mode, "checks":checks, "failures":failures,
		"captures":captures, "observations":observations, "engine":Engine.get_version_info(),
		"display":DisplayServer.get_name(), "renderer":RenderingServer.get_current_rendering_method(),
		"adapter":RenderingServer.get_video_adapter_name(), "editor_hint":Engine.is_editor_hint(),
		"hardware_acceptance":false, "limitations":["Actual controls and viewport data; software Vulkan is not owner-GPU performance.",
		"Map inspection preserves layer coverage and filtering; emission response clips above display white."]}

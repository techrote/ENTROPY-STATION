extends CanvasLayer
## Ordinary game UI. No synthetic avatar, objective movement or hidden metrics.
signal action_requested(action: String, payload: Variant)
var labels: Dictionary = {}
var settings_panel: PanelContainer
var help_panel: PanelContainer
var _settings: Dictionary = {}
var _updating: bool = false
var _intro_panel: PanelContainer
var _readout_panel: PanelContainer
var _compact: bool = false

func _ready() -> void:
	layer = 50
	var top := PanelContainer.new()
	_intro_panel=top
	top.position = Vector2(24,20)
	top.size = Vector2(930,76)
	top.add_theme_stylebox_override("panel", _panel(Color(0.025,0.042,0.052,0.88), Color(0.22,0.42,0.43,0.6)))
	add_child(top)
	var box := VBoxContainer.new(); top.add_child(box)
	_label(box, "title", "ENTROPY STATION  /  THE MOORING LOOM", 22, Color("dfcba7"))
	_label(box, "subtitle", "PREHISTORIC ORBITAL · REMOTE RELAY ACTIVE · EXPERIMENTAL 007", 14, Color("89acae"))
	var metrics := PanelContainer.new(); metrics.position = Vector2(1464,20); metrics.size = Vector2(432,76)
	metrics.add_theme_stylebox_override("panel", _panel(Color(0.025,0.042,0.052,0.88),Color(0.22,0.42,0.43,0.6)))
	add_child(metrics); var m := VBoxContainer.new(); metrics.add_child(m)
	_label(m,"metrics","— FPS · — ms · physics 60 Hz",17,Color("b9d9d5"))
	_label(m,"backend","Rapier2D 0.36.1 · Godot 4.7.2 · planar XY",14,Color("8ba5a5"))
	var readout := PanelContainer.new();_readout_panel=readout; readout.position = Vector2(24,114); readout.size = Vector2(400,254)
	readout.add_theme_stylebox_override("panel", _panel(Color(0.025,0.042,0.052,0.84),Color(0.22,0.42,0.43,0.35)))
	add_child(readout); var data := VBoxContainer.new();data.add_theme_constant_override("separation",9);readout.add_child(data)
	_label(data,"actor","KESTREL / ORBITAL LANDER",20,Color("e4c080"))
	_label(data,"telemetry","",16,Color("c0d4d4"))
	_label(data,"environment","",16,Color("a1b9ba"))
	_label(data,"objective","Approach the illuminated berth. Land gently, then X to secure.",17,Color("d2c7a8"),true)
	var footer := PanelContainer.new();footer.position = Vector2(24,995);footer.size = Vector2(1872,61)
	footer.add_theme_stylebox_override("panel",_panel(Color(0.02,0.034,0.044,0.9),Color(0.18,0.3,0.32,0.5)))
	add_child(footer); var f := VBoxContainer.new();footer.add_child(f)
	_label(f,"controls","W thrust · A/D turn · Q/E lateral · R upright · Shift brake · X secure · G deploy/recover · F interact · 1–4 actors · F1 help · F2 settings · F5 save · F9 load",16,Color("b7c5c1"))
	_label(f,"interaction","",16,Color("8ce0d1"))
	var message := Label.new(); message.position=Vector2(460,905);message.size=Vector2(1000,70);message.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;message.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	message.add_theme_font_size_override("font_size",21);message.add_theme_color_override("font_color",Color("ead5a2"));message.add_theme_color_override("font_shadow_color",Color(0,0,0,0.85));message.add_theme_constant_override("shadow_offset_x",2);message.add_theme_constant_override("shadow_offset_y",2)
	add_child(message);labels.message=message
	var nav:=Label.new();nav.position=Vector2(670,112);nav.size=Vector2(580,40);nav.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;nav.add_theme_font_size_override("font_size",20);nav.add_theme_color_override("font_color",Color("e6c78d"));nav.add_theme_color_override("font_shadow_color",Color(0,0,0,0.9));nav.add_theme_constant_override("shadow_offset_x",2);nav.add_theme_constant_override("shadow_offset_y",2);add_child(nav);labels.navigation=nav
	_build_help();_build_settings()
	for node in [top,metrics,readout,footer]:
		node.mouse_filter=Control.MOUSE_FILTER_IGNORE

func _panel(fill: Color, border: Color) -> StyleBoxFlat:
	var style:=StyleBoxFlat.new();style.bg_color=fill;style.border_color=border
	style.set_border_width_all(1);style.set_corner_radius_all(6);style.content_margin_left=17;style.content_margin_right=17;style.content_margin_top=11;style.content_margin_bottom=11
	return style

func _label(parent: Node, id: String, text: String, size: int, color: Color, wrap: bool=false) -> Label:
	var label:=Label.new();label.text=text;label.add_theme_font_size_override("font_size",size);label.add_theme_color_override("font_color",color)
	if wrap:
		label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;label.custom_minimum_size=Vector2(360,65)
	parent.add_child(label);labels[id]=label;return label

func _button(parent: Node, text: String, action: String, payload: Variant=null) -> void:
	var button:=Button.new();button.text=text;button.custom_minimum_size.y=40;button.add_theme_font_size_override("font_size",18)
	button.pressed.connect(func():action_requested.emit(action,payload));parent.add_child(button)

func _build_help() -> void:
	help_panel=PanelContainer.new();help_panel.position=Vector2(450,140);help_panel.size=Vector2(1020,760);help_panel.visible=false
	help_panel.add_theme_stylebox_override("panel",_panel(Color(0.023,0.036,0.046,0.97),Color("6aa8a7")))
	add_child(help_panel);var box:=VBoxContainer.new();box.add_theme_constant_override("separation",17);help_panel.add_child(box)
	_label(box,"help_title","THE MOORING LOOM  /  FIELD NOTES",27,Color("e3c38c"))
	var text:=Label.new();text.add_theme_font_size_override("font_size",19);text.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;text.custom_minimum_size=Vector2(950,510)
	text.text="A derelict mooring frame hangs inside an older orbital. Your relay operates four machines. Select one by number. The others remain in place and keep drawing power.\n\n1  Kestrel spacecraft: W thrust, A/D rotate, Q/E lateral jets, R upright assist, Shift strong airbrake. Land on the amber berth and X to secure or release.\n2  Mote drone: same controls at compact scale. G releases the cradle, or recovers near a slow spacecraft. Reach the high service shutter and F to open it.\n3  Tumbler: A/D rolls, hold W to charge the flywheel, Space to hop, R to counterspin and recover.\n4  Rook buggy: A/D drives actual sprung wheels, Space hops, Q/E leans in air, Shift brakes.\n\nRestore the service generator inside the gallery with F. Power enables the main gate, lift, artificial gravity, charging and air reserve. F operates nearby controls and collects the archive salvage upstairs. Open gates vent real gas; gravity failure changes actual planar forces. Robots use energy rather than breathing oxygen.\n\nReturn the drone to its spacecraft cradle, G to recover it, select1 and X to release the berth. Save with F5 and resume with F9. F2 opens flight assistance, camera, survival and quality settings. Mouse wheel adjusts zoom."
	box.add_child(text);_button(box,"Close field notes  [F1]","help")

func _build_settings() -> void:
	settings_panel=PanelContainer.new();settings_panel.position=Vector2(530,125);settings_panel.size=Vector2(860,790);settings_panel.visible=false
	settings_panel.add_theme_stylebox_override("panel",_panel(Color(0.023,0.036,0.046,0.97),Color("6aa8a7")))
	add_child(settings_panel);var box:=VBoxContainer.new();box.add_theme_constant_override("separation",12);settings_panel.add_child(box)
	_label(box,"settings_title","FLIGHT DECK  /  CONFIGURATION",26,Color("e3c38c"))
	_option(box,"Flight assistance","assistance",["assisted","damped","drift","vector"])
	_option(box,"Camera profile","camera_profile",["flight","exploration","precision","comfort"])
	_option(box,"Actor camera handoff","camera_handoff",["smooth","calm","instant"])
	_slider(box,"Camera zoom","camera_zoom",0.45,1.8,0.05,1.0)
	_slider(box,"Camera response","camera_follow_speed",2.0,12.0,0.5,5.0)
	_slider(box,"Flight lookahead (seconds)","camera_lookahead_s",0.0,0.8,0.05,0.45)
	_option(box,"Survival complexity","survival",["relaxed","standard","survival"])
	_option(box,"Graphical detail","quality",["high","medium","low"])
	_option(box,"Frame cap","frame_cap",["60","120","unlimited"])
	_label(box,"settings_note","Vector assistance gives direct WASD flight guidance. Assisted flight uses body thrust and rapid attitude control; Damped and Drift provide progressively less automatic stabilisation.",16,Color("a6bdbc"),true)
	var row:=HBoxContainer.new();box.add_child(row);_button(row,"Save expedition  [F5]","save");_button(row,"Load expedition  [F9]","load");_button(row,"Resume  [F2]","settings")
	_button(box,"New expedition — archive current world and previous save","new_expedition")

func _option(parent: Node, title: String, key: String, values: Array) -> void:
	var row:=HBoxContainer.new();parent.add_child(row)
	var label:=Label.new();label.text=title;label.custom_minimum_size.x=320;label.add_theme_font_size_override("font_size",18);row.add_child(label)
	var option:=OptionButton.new();option.custom_minimum_size=Vector2(420,37);option.add_theme_font_size_override("font_size",18)
	for value in values:option.add_item(str(value).capitalize())
	option.item_selected.connect(func(index:int):
		if not _updating:action_requested.emit("setting",{"key":key,"value":values[index]}))
	row.add_child(option);labels[key]=option;option.set_meta("values",values)

func _slider(parent: Node, title: String, key: String, minimum: float, maximum: float, step: float, value: float) -> void:
	var row:=HBoxContainer.new();parent.add_child(row)
	var label:=Label.new();label.text=title;label.custom_minimum_size.x=320;label.add_theme_font_size_override("font_size",18);row.add_child(label)
	var slider:=HSlider.new();slider.min_value=minimum;slider.max_value=maximum;slider.step=step;slider.value=value;slider.custom_minimum_size=Vector2(420,32)
	slider.value_changed.connect(func(v:float):
		if not _updating:action_requested.emit("setting",{"key":key,"value":v}))
	row.add_child(slider);labels[key]=slider

func sync_settings(settings: Dictionary) -> void:
	_updating=true
	for key in settings:
		if not labels.has(key):continue
		var node=labels[key]
		if node is OptionButton:
			var values:Array=node.get_meta("values");var index:int=values.find(settings[key]);node.select(maxi(0,index))
		elif node is HSlider:node.value=float(settings[key])
	_updating=false

func toggle_help() -> void:
	help_panel.visible=not help_panel.visible
	if help_panel.visible:
		settings_panel.visible=false
		var buttons: Array=help_panel.find_children("*","Button",true,false)
		if not buttons.is_empty():buttons[0].grab_focus.call_deferred()
	else:get_viewport().gui_release_focus()
func toggle_settings() -> void:
	settings_panel.visible=not settings_panel.visible
	if settings_panel.visible:
		help_panel.visible=false
		labels.assistance.grab_focus.call_deferred()
	else:get_viewport().gui_release_focus()
func menu_visible() -> bool:
	return settings_panel.visible or help_panel.visible
func update_state(data: Dictionary) -> void:
	for key in ["actor","telemetry","environment","objective","metrics","interaction","message","controls","navigation"]:
		if data.has(key):labels[key].text=str(data[key])

func compact_after_intro(elapsed: float, moving: bool) -> void:
	if elapsed>8.0 and not _compact:
		_compact=true
		labels.title.text="THE MOORING LOOM"
		labels.title.add_theme_font_size_override("font_size",18)
		labels.subtitle.hide()
		_intro_panel.size=Vector2(286,48)
		_readout_panel.position.y=86.0
	_readout_panel.modulate.a=0.65 if _compact and moving and not menu_visible() else 1.0

class_name main_scene extends Control

static var main:main_scene

const default_project_name:String = 'untitled project*'
var current_project_name:String = default_project_name

var last_exported_image_name:String
var last_exported_location:String

var viewport:Image:
	get():
		return %SubViewport.get_texture().get_image()

var current_code:String:
	get():
		return %code.text
	set(value):
		%code.text = value

var layers:Array[Layer]
var last_index:int = -1

var alpha_helper:alpha_fix = alpha_fix.new()
var undef_layer_param:Array[shader_variant_helper.shader_uniform]

func _ready() -> void:
	main = self
	
	%apply.pressed.connect(rewrite_pass)
	%layer.pressed.connect(instance_layer)
	%reset.pressed.connect(set_context)
	%code.text_changed.connect(
		func():
			var index = last_index ; var text = %code.text
			%"value panel".disabled = true
			await get_tree().create_timer(1.5).timeout
			if last_index != index:
				%"value panel".disabled = false ; return
			if %code.text != text: return
			apply_shader()
			
	)
	
	get_window().files_dropped.connect(on_file_dropped)
	apply_shader()

func on_file_dropped(files:PackedStringArray):
	var extensions = file_utility.supported_formats.keys()
	if files.size() == 0: return
	for file in files: #if a whole bunch are dropped in, just get the first valid one
		if !extensions.has(file.get_extension()): continue
		load_image(file)
		return 
	printerr('no dropped file had any supported format')

func load_image(path:String):
	var texture = file_utility.load_image(path)
	%sprite.texture = texture
	apply_shader()

func save_image(path:String):
	return file_utility.save_image(path,%sprite.texture)


func _process(_delta: float) -> void:
	$"image view/center container".pivot_offset = $"image view/center container".size/2.0
	%reset.disabled = last_index == -1
	
	var title_string = ('%s | %s' % [current_project_name,monitor()]) if OS.get_name() != 'Web' else monitor()
	DisplayServer.window_set_title(title_string)
	
func monitor() -> String:
	if not OS.has_feature("editor"): return 'effectinator!! ^-^'
	var MEM_PEAK = OS.get_static_memory_peak_usage() 
	var MEM_static = OS.get_static_memory_usage() 
	var VRAM = Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)
	
	var humanized = [String.humanize_size(MEM_static),String.humanize_size(MEM_PEAK),String.humanize_size(VRAM)]
	return '%s / %s | VRAM: %s' % humanized



func apply_shader(shader_code:String = current_code,idx:int = last_index):
	%SubViewport.size = get_canvas_size()
	%sprite.material = shader_loader.define_shader(shader_code)
	if idx >= 0:
		var layer = layers.get(idx)
		layer.code = shader_code
		layer.set_layer_name(get_layer_name(layer.index))
	apply_layer_param()
	%"value panel".recontext()
	%"value panel".disabled = shader_loader.in_error_state

func instance_layer(map:Dictionary = {}):
	last_index = layers.size()
	var layer = Layer.new()
	%layer_list.add_child(layer)
	layers.push_back(layer)
	
	if map.is_empty():
		layer.code = current_code ; layer.index = last_index 
		layer.set_layer_name(get_layer_name(layer.index)) ; set_context()
		#this prevents already established layers from changing names after a lower layer is deleted
	else:
		layer.map(map)
	
	layer.code_requested.connect(func():
		set_context(layer.code,layers.find(layer))
	)
	layer.erase_requested.connect(func():
		layer.queue_free() ; layers.erase(layer)
	)


func get_layer_name(last_known_idx:int):
	var layer_name = 'Layer %s' % last_known_idx
	
	if !current_code.contains('//layer_name'): return layer_name
	
	var regex = RegEx.new()
	regex.compile("//layer_name = '([\\s\\S]+?)'")
	var r_match = regex.search(current_code)
	
	if r_match != null:
		layer_name = r_match.strings[-1] #group 2 / last group
	
	return layer_name

#canvas scale, multiplicative
func get_canvas_size():
	if %sprite.texture == null: return Vector2.ZERO
	var canvas_size = get_image_size()
	
	if !current_code.contains('canvas_size'): return canvas_size
	
	var mult = get_vector('canvas_size')
	if mult == Vector2.INF: return canvas_size
	
	canvas_size *= mult
	return clamp(canvas_size,Vector2.ZERO,Vector2(4096,4096))

#image size in pixels
func get_image_size():
	if %sprite.texture == null: return Vector2.ZERO
	var base = %sprite.texture.get_size()
	
	if !current_code.contains('image_size'): return base
	var target_size = get_vector('image_size')
	if target_size == Vector2.INF: return base
	return clamp(target_size,Vector2.ZERO,Vector2(4096,4096))

func get_vector(vector_name:String):
	var vector = Vector2.INF
	var regex = RegEx.new()
	regex.compile("\\/\\/%s = \\[(\\d+(\\.?\\d+?)?),(\\d+(\\.?\\d+?)?)\\]" % vector_name)
	
	var r_match = regex.search(current_code)
	
	if r_match != null:
		var string:String = r_match.strings[0]
		var start = string.find('[') ; var end = string.find(']')
		
		if (start == -1) || (end == -1): return vector
		string = string.substr(start,end)
		
		var parse = JSON.parse_string(string)
		vector = Vector2(parse[0],parse[1])
	return vector

var is_panning = false ; var mouse_left_pressed = false

func _unhandled_input(event: InputEvent) -> void:
	
	var pan_bounds = $"image view/center container".size + (Vector2.ONE * 1000.0)
	var container_scale = $"image view".scale
	var zoom = (Vector2.ONE * 10.0) * (2.0 if Input.is_action_pressed('ui_shift') else 1.0)
	
	mouse_default_cursor_shape = Control.CURSOR_ARROW if !is_panning else Control.CURSOR_DRAG
	is_panning = (Input.is_action_pressed('ui_accept') || mouse_left_pressed) and !%code.has_focus()
	zoom *= get_process_delta_time() * container_scale
	
	if event is InputEventMouseMotion and is_panning:
		var new_position = $"image view/center container".position + event.relative / container_scale
		for i in ['x','y']:  if !(new_position[i] > -pan_bounds[i] and new_position[i] < pan_bounds[i]): return
		$"image view/center container".position = new_position
	
	if !(event is InputEventMouseButton): return 
	if !event.is_pressed(): mouse_left_pressed = false ; return
	if %code.is_hovered(): return
	
	if event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		%code.release_focus() ; mouse_left_pressed = true
	
	if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		container_scale += zoom if event.button_index == MOUSE_BUTTON_WHEEL_UP else -zoom

	$"image view".scale = clamp(container_scale,Vector2(0.05,0.05),Vector2(200,200))

func set_context(code:String = '', index:int = -1,store:bool = true) -> void:
	if store: store_layer_param()
	current_code = code ; last_index = index
	%code.clear_undo_history()
	$"image view/center container".position = -1.0 * ($"image view/center container".pivot_offset)
	apply_shader()


#had to do this because the value panel only reacts/applies shader values when its open
#so it never really knows about layers n stuff, just how to modify it
func store_layer_param():
	var params = shader_variant_helper.runtime_shader_param(%sprite.material)
	if !(last_index in range(layers.size())): 
		undef_layer_param = params ; return
	
	undef_layer_param.clear()
	var layer = layers.get(last_index)
	if layer == null: return
	layer.stored_param = params

func apply_layer_param():
	if !(last_index in range(layers.size())):
		if undef_layer_param.is_empty(): return
		assign_params(undef_layer_param)
		undef_layer_param = shader_variant_helper.runtime_shader_param(%sprite.material)
		return
	
	
	var layer = layers.get(last_index)
	if %sprite.material == null || layer == null: return
	if layer.stored_param.is_empty(): return
	assign_params(layer.stored_param)
	layer.stored_param = shader_variant_helper.runtime_shader_param(%sprite.material)

func assign_params(params:Array[shader_variant_helper.shader_uniform]) -> void:
	var by_name = {}
	
	for param in params:
		by_name[param.name] = param
	
	for param in shader_variant_helper.runtime_shader_param(%sprite.material):
		var stored = by_name.get(param.name)
		if stored == null: continue
		if stored.type != param.type: return
		%sprite.material.set_shader_parameter(param.name,stored.current_value)

func rewrite_pass() -> void:
	if last_index >= 0 and Input.is_action_pressed('ui_ctrl'):
		var layer = layers.get(last_index)
		layer.erase_requested.emit()
	
	%sprite.texture = alpha_helper.fix_alpha(viewport)
	set_context()

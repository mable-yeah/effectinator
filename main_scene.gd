class_name main_scene extends Control


const default_project_name:String = 'untitled project*'
var current_project_name:String = default_project_name
var last_accessed_location:String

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
	%apply.pressed.connect(rewrite_pass)
	%layer.pressed.connect(instance_layer)
	%reset.pressed.connect(set_context)
	
	%export.pressed.connect(export_dialog)
	%save_project.pressed.connect(format_project)
	%load_project.pressed.connect(load_project)
	
	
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





func export_dialog():
	var dialog = file_utility.get_dialog(self,false)
	#location write needs to be off for this one, because it uses its own variable
	
	dialog.title = 'pick a location to save the image'
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	
	dialog.current_dir = last_exported_location if !last_exported_location.is_empty() \
	else OS.get_system_dir(OS.SYSTEM_DIR_PICTURES)
	dialog.current_file = last_exported_image_name
	
	var formats = file_utility.get_supported()

	if dialog is FileDialog_web: 
		formats.resize(1) ; dialog.set_data(save_image(''))
		
	
	dialog.set_filters(formats)
	
	
	dialog.popup()
	dialog.file_selected.connect(
		func(path:String):
			dialog.call_deferred("queue_free")
			if path == '':return
			save_image(path)
			last_exported_location = path.get_base_dir()
			last_exported_image_name = path.get_file().get_basename()
	)


func project_save_dialog(data:String):
	var dialog = file_utility.get_dialog(self)
	dialog.title = 'pick a location to save the project'
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	
	dialog.current_dir = file_utility.last_accessed_location
	dialog.current_file = current_project_name
	
	dialog.set_filters(['*.eff']) #just bullshitting
	
	if dialog is FileDialog_web:
		dialog.set_data(data)
	dialog.popup()
	dialog.file_selected.connect(
		func(path:String):
			dialog.call_deferred("queue_free")
			if path == '':return
			var file = FileAccess.open(path,FileAccess.WRITE)
			file.store_string(data) ; file.close()
			last_accessed_location = path.get_base_dir()
			current_project_name = path.get_file().get_basename()
	)

func format_project():
	var layers_data:PackedStringArray = []
	for layer in layers:
		layers_data.push_back(layer.saveify())
	
	var image:Image = %sprite.texture.get_image()
	image.clear_mipmaps()
	var image_data = {
		'layers':layers_data,
		'size':[image.get_size().x,image.get_size().y],
		'format':image.get_format(),
		'data':image.get_data().hex_encode(),
		'hash':hash(image.get_data())
	}
	
	var out = JSON.stringify(image_data,"   ",false,true)
	project_save_dialog(out)

func load_project():
	%code.set_caret_line(0) ; %code.set_caret_column(0)
	var dialog = file_utility.get_dialog(self)
	dialog.title = 'pick a .eff file'
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	
	dialog.current_dir = file_utility.last_accessed_location
	dialog.current_file = ('%s.eff' % current_project_name) \
	if default_project_name != current_project_name else ''
	
	dialog.set_filters(['*.eff']) #just bullshitting
	dialog.popup()
	dialog.file_selected.connect(
		func(path:String):
			var file_text:String = path
			dialog.call_deferred("queue_free")
			
			if !(dialog is FileDialog_web):
				var file = FileAccess.open(path,FileAccess.READ)
				if FileAccess.get_open_error() != OK: 
					print(error_string(FileAccess.get_open_error()))
					return
				file_text = file.get_as_text()
			
			for layer in layers: layer.free()
			layers.clear()
			
			var data:Dictionary = JSON.parse_string(file_text)
			var stored_layers:Array = data.get('layers',[])
			var image_data:PackedByteArray = data.get('data',PackedByteArray([0,0,0,0]).hex_encode()).hex_decode()
			var image_size:Array = data.get('size',[0.0,0.0])
			
			var image_hash:int = data.get('hash',hash(image_data)) 
			#if there is no hash, just trust the image
			
			var format:Image.Format = data.get('format',5) as Image.Format
			
			if hash(image_data) != image_hash: 
				printerr('mismatching hash, image data may be malformed')
				return 
			
			image_size.resize(2)
			if image_size.has(null): image_size[image_size.find(null)] = 0.0
			
			var image = Image.create_from_data(image_size[0],image_size[1],false,format,image_data)
			image.generate_mipmaps()
			
			var texture = ImageTexture.create_from_image(image)
			
			%sprite.texture = texture
			
			for layer in stored_layers:
				layer = JSON.parse_string(layer)
				if !(layer is Dictionary): continue
				instance_layer(layer)
			
			set_context('',-1,false)
			last_accessed_location = path.get_base_dir()
			current_project_name = path.get_file().get_basename()
	)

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
	file_utility.save_image(path,%sprite.texture)


func _process(_delta: float) -> void:
	$CenterContainer.pivot_offset = $CenterContainer.size/2.0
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


func _unhandled_input(event: InputEvent) -> void:
	var vector = $CenterContainer.scale
	
	var zoom = Vector2.ONE * 10.0
	if Input.is_action_pressed('ui_shift'):
		zoom *= 2.0
	
	zoom *= get_process_delta_time() * vector
	
	if !(event is InputEventMouseButton): return 
	if !event.is_pressed(): return
	if %code.is_hovered(): return
	
	if event.button_index == MOUSE_BUTTON_WHEEL_UP:
		vector += zoom
	if event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		vector -= zoom
	$CenterContainer.scale = clamp(vector,Vector2(0.05,0.05),Vector2(200,200))

func set_context(code:String = '', index:int = -1,store:bool = true) -> void:
	if store: store_layer_param()
	current_code = code ; last_index = index
	%code.clear_undo_history()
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

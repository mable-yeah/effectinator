class_name file_utility

static var last_accessed_location:String

static var supported_formats:Dictionary[String,format_container] = {
	'png':format_container.new('load_png_from_buffer','save_png'),
	'jpg':format_container.new('load_jpg_from_buffer','save_jpg'),
}

static func get_supported() -> PackedStringArray:
	var formats = file_utility.supported_formats.keys()
	for i in formats.size():
		var format = formats[i]
		format = '*.%s' % format
		formats[i] = format
	return formats

static func get_dialog(parent:Node,allow_location_write:bool = true) -> Variant:
	if last_accessed_location.is_empty():
		last_accessed_location = OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	
	var dialog = FileDialog.new()
	
	if OS.get_name() == 'Web':
		dialog.free()
		dialog = FileDialog_web.new()
	
	parent.add_child(dialog)
	dialog.use_native_dialog = true
	
	if allow_location_write:
		dialog.file_selected.connect(
			func(path:String): last_accessed_location = path.get_base_dir()
		)
	
	dialog.close_requested.connect(
		func(): dialog.call_deferred("queue_free")
	)
	dialog.canceled.connect(
		func(): dialog.call_deferred("queue_free")
	)
	return dialog

static func load_image(path:String) -> Texture2D:
	if path.begins_with('data:image/'): return load_image_base64(path)
	if !FileAccess.file_exists(path): printerr("file doesn't exist %s" % path.get_basename()) ; return null
	var Read = FileAccess.open(path,FileAccess.READ)
	if Read == null: printerr(error_string(FileAccess.get_open_error())) ; return null
		
	var Data = Read.get_buffer(Read.get_length())
	var image = Image.new()
	
	var function = supported_formats.get(path.get_extension(),null)
	if function == null: 
		printerr('could not find a valid read function for "%s"' % path.get_extension())
		return null
	
	image.call(function.read,Data)
	Read.close()
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)

static func load_image_base64(image_data:String) -> Texture2D:
	var image = Image.new()
	var buffer := image_data.split(",")
	var type = buffer[0].trim_prefix('data:image/').trim_suffix(';base64')
	var Data = Marshalls.base64_to_raw(buffer[1])
	
	if type == 'jpeg': type = 'jpg'
	
	var function = supported_formats.get(type,null)
	if function == null: 
		printerr('could not find a valid read function for "%s"' % type)
		return null
	
	image.call(function.read,Data)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


static func save_image(path:String,texture:Texture2D):
	var image:Image = texture.get_image()
	image.clear_mipmaps()
	image.convert(Image.FORMAT_RGBA8)
	
	if path.is_empty():
		var buffer = image.save_png_to_buffer()
		return Marshalls.raw_to_base64(buffer)
		#if the path is blank instead send in data, as JS doesnt return paths
		#so we do it backwards/before calling the file explorer
	
	var function = supported_formats.get(path.get_extension(),null)
	if function == null: 
		printerr('could not find a valid write function for "%s"' % path.get_extension())
		return 
	var save_call = image.call(function.write,path)
	
	if save_call != Error.OK: print(error_string(save_call))


static func process_eff_data(raw_data:String):
	var data:Dictionary = JSON.parse_string(raw_data)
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
	var parsed_layers = []
	
	for layer in stored_layers:
		layer = JSON.parse_string(layer)
		if !(layer is Dictionary): continue
		parsed_layers.append(layer)
	
	
	return {
		'texture':texture,
		'layers':parsed_layers
	}
	



class format_container:
	#both of these method strings should exist in Image
	var read:String
	var write:String
	
	func _init(p_read:String,p_write:String) -> void:
		read = p_read
		write = p_write

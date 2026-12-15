class_name file_utility

static var last_accessed_location:String

static var supported_formats:Dictionary[String,format_container] = {
	'png':format_container.new('load_png_from_buffer','save_png'),
	'jpg':format_container.new('load_jpg_from_buffer','save_jpg')
}

static func get_supported() -> PackedStringArray:
	var formats = file_utility.supported_formats.keys()
	for i in formats.size():
		var format = formats[i]
		format = '*.%s' % format
		formats[i] = format
	return formats

static func get_dialog(parent:Node,allow_location_write:bool = true) -> Variant:
	var dialog = FileDialog.new() 
	if OS.get_name() == 'Web':
		dialog.free()
		dialog =  FileDialog_web.new()
	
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
	var texture = ImageTexture.create_from_image(image)
	
	return texture


#

static func save_image(path:String,texture:Texture2D):
	var image:Image = texture.get_image()
	image.clear_mipmaps()
	image.convert(Image.FORMAT_RGBA8)
	
	if path == '':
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

class format_container:
	#both of these method strings should exist in Image
	var read:String
	var write:String
	
	func _init(p_read:String,p_write:String) -> void:
		read = p_read
		write = p_write

class_name shader_variant_helper

static func runtime_shader_param(shader_mat:ShaderMaterial) -> Array[shader_uniform]:
	if shader_mat == null: return []
	var shader_code = shader_mat.get_shader().code
	var uniform_list = shader_mat.get_shader().get_shader_uniform_list()
	var names:Array[shader_uniform]
	for uniform in uniform_list:
		if uniform.name == '____________': continue
		var current_value = shader_mat.get_shader_parameter(uniform.name)
		var param = shader_uniform.new(uniform.name,uniform.type,uniform.hint_string,current_value)
		param = get_default_param_state(shader_code,param)
		names.append(param)
	return names

static func get_default_param_state(p_code:String,param:shader_uniform,override := '') -> shader_uniform:
	var type  = param.type_strung if override.is_empty() else override
	if type.ends_with('i'): type = 'i' + type.remove_chars('i') #if its vec2i flip it so its ivec2
	
	if type == 'Color': #need this to catch colors specifically
		var value:shader_uniform = param
		var val_str = param.value_string
		for i in ['vec3','vec4']:
			value = get_default_param_state(p_code,param,i)
			if value.value_string != val_str: 
				value.value_string = color_format(value.value_string.replace(i,''))
				break
		return value
	
	var expr = '(uniform\\s+%s\\s+%s(\\s+:.+)?\\s+=)(.+)(?=;)' % [type,param.name]
	var regexr = RegEx.create_from_string(expr)
	var search = regexr.search(p_code)
	if search == null: 
		return param
	
	var default = search.get_string(search.get_group_count())
	if default == null: return param
	default = default.strip_edges()
	
	#flip ivec2 back to vec2i :/ this is needed because if not str_to_var() doesnt work on it
	if default.begins_with('ivec'): 
		var ivec = Vector2(0,default.find('c') + 2) 
		var sub = default.substr(ivec.x,ivec.y) 
		sub = sub.remove_chars('i') + 'i'
		default = sub + default.erase(ivec.x,ivec.y)

	param.value_string = default
	return param
	#usually the second capturing group should be the default value but if it isnt,
	#then ... farkkk bro idk

static func color_format(value:String) -> String:
	value = value.remove_chars('()')
	var split = value.split(',',false)
	if split.size() != 4: split.append('1')
	return 'Color(%s)' % ', '.join(split)
	#(0,0,0,0) -> (0, 0, 0, 0) str_to_var is picky abt this

class shader_uniform: 
	var name:String
	var type:Variant.Type
	var value_string:String
	var current_value:Variant
	var hint_string:String
	
	var default_value:Variant:
		get():
			return type_convert(str_to_var(value_string.replace('vec','Vector')),type)
	
	var type_strung:String:
		get():
			return type_string(type).replace('Vector','vec')

	func _init(p_name:String,p_type:int,p_hint:String,p_current:Variant) -> void:
		name = p_name ; type = p_type as Variant.Type 
		hint_string = p_hint ; current_value = p_current
	
	func debug_format():
		return 'name: %s, type: %s, default value: %s' % [name, type_strung,default_value]
	

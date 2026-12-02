class_name shader_variant_helper

static func runtime_shader_param(shader_mat:ShaderMaterial) -> Array[shader_uniform]:
	if shader_mat == null: return []
	var shader_code = shader_mat.get_shader().code
	var uniform_list = shader_mat.get_shader().get_shader_uniform_list()
	var names:Array[shader_uniform]
	for uniform in uniform_list:
		if uniform.name == '____________': continue
		var current_value = shader_mat.get_shader_parameter(uniform.name)
		var param = shader_uniform.new(uniform.name,uniform.type,current_value)
		param = get_default_param_state(shader_code,param)
		names.append(param)
	return names

static func get_default_param_state(p_code:String,param:shader_uniform) -> shader_uniform:
	var expr = '(uniform\\s+%s\\s+%s\\s+=)(.+)(?=;)' % [param.type_strung,param.name]
	var regexr = RegEx.create_from_string(expr)
	var search = regexr.search(p_code)
	
	if search == null: return param
	var default = search.get_string(2)
	if default == null: return param
	
	default = default.strip_edges()
	param.value_string = default
	return param
	#usually the second capturing group should be the default value but if it isnt,
	#then ... farkkk bro idk

class shader_uniform: 
	var name:String
	var type:Variant.Type
	var value_string:String
	var current_value:Variant
	
	
	var default_value:Variant:
		get():
			return type_convert(str_to_var(value_string.replace('vec','Vector')),type)
	
	var type_strung:String:
		get():
			return type_string(type).replace('Vector','vec')

	func _init(p_name:String,p_type:int,p_current:Variant) -> void:
		name = p_name ; type = p_type as Variant.Type ; current_value = p_current
	
	func debug_format():
		return 'name: %s, type: %s, default value: %s' % [name, type_strung,default_value]
	

class_name godot_shaders_api extends Node

signal finished_parsing

const base_path := 'https://godotshaders.com'
const endpoint_path := "/wp-json/shader_data/shader"
const shader_list_url:PackedStringArray = ['shader-sitemap.xml','shader-sitemap2.xml','shader-sitemap3.xml']

static var shader_url_list:Array[Dictionary]

var path_to_api:String:
	get():
		return base_path.path_join(endpoint_path.path_join(shader_id))

var shader_url:String
var shader_id:String
var shader_code:String



func _init(p_url:String) -> void:
	if p_url.begins_with(base_path): shader_url = p_url


func _ready() -> void:
	var id_req = shader_id_request.new(shader_url) ; add_child(id_req)
	await id_req.request_completed
	
	shader_id = id_req.shader_id
	id_req.queue_free()
	
	var code_req = shader_code_request.new(path_to_api) ; add_child(code_req)
	await code_req.request_completed
	
	shader_code = code_req.shader_code
	code_req.queue_free()
	finished_parsing.emit()

static func get_shader_list() -> Array[Dictionary]:
	var list = godot_shaders_api.shader_list_request.new()
	Engine.get_main_loop().root.add_child.call_deferred(list)
	
	await list.parsed_all_urls
	shader_url_list = list.shader_list
	list.queue_free()
	return shader_url_list


class shader_id_request extends HTTPRequest:
	const err = 'cannot find a shader id for provided url'
	var regex := RegEx.new()
	var shader_id: String
	var url:String
	
	func _init(p_url:String) -> void:
		regex.compile('(shader_id=)\\d+') ; url = p_url
	
	
	func _ready() -> void:
		request_completed.connect(shader_id_request_completed)
		if url.is_empty(): return
		request(url)
	
	func shader_id_request_completed(_r,err_code:int, _h, body:PackedByteArray):
		if err_code != 200: 
			OS.alert('response code %s, please report this ..maybe!!' % err_code)
			return
		var response = body.get_string_from_utf8()
		
		var reg_match = regex.search(response)
		if reg_match == null: printerr(err) ; return
		
		var strings:Array = reg_match.strings
		if strings.is_empty():  printerr(err) ; return
		
		var id = strings.front()
		var split:Array = id.split('=',false,2)
		shader_id = split.back()

class shader_code_request extends HTTPRequest:
	const err = 'cannot find valid code for provided url'
	var url:String
	var shader_code: String
	
	func _init(p_url:String) -> void:
		url = p_url
	
	func _ready() -> void:
		request_completed.connect(shader_code_request_completed)
		if url.is_empty(): return
		request(url)
	
	func shader_code_request_completed(_r,err_code:int, _h, body:PackedByteArray):
		if err_code != 200: printerr('response code %s' % err_code) ; return
		var response = body.get_string_from_utf8()
		var data = JSON.parse_string(response)
		shader_code = data.get('code','')


class shader_list_request extends HTTPRequest:
	const err = 'cannot find compile a shader list for provided url'
	
	var regex = RegEx.new()
	var shader_list:Array[Dictionary]
	var urls:PackedStringArray
	var dest_url:String
	signal parsed_all_urls
	
	#this unused one just gathers the shader url, the other one captures the other info too
	#'(?!<loc>)https:\\/\\/godotshaders\\.com\\/shader\\/.+(?=<\\/loc>)'
	func _init(p_dest:String = base_path,p_url:PackedStringArray = shader_list_url) -> void:
		regex.compile('<url>[\\s\\S]+?<\\/url>')
		urls = p_url ; dest_url = p_dest
		
	
	func _ready() -> void:
		request_completed.connect(list_request)
		if urls.is_empty() || dest_url.is_empty(): return
		for url in urls:
			request(dest_url.path_join(url))
			await request_completed

		parsed_all_urls.emit()

	func list_request(_r,err_code:int, _h, body:PackedByteArray):
		if err_code != 200: printerr('response code %s' % err_code) ; return
		var response = body.get_string_from_utf8()
		var reg_match = regex.search_all(response)
		if reg_match.is_empty(): printerr(err) ; return
		for shader in reg_match: 
			var data = format(shader.strings[0])
			if !('image' in data): continue
			shader_list.push_back(data)

	func format(raw_data:String) -> Dictionary:
		var start_url = raw_data.find('<loc>') + 5
		var end_url = raw_data.find('</loc>')
		var start_image = raw_data.find('<image:loc>') + 11 
		var end_image = raw_data.find('</image:loc>')
		var data = {}
		if start_url > -1 and end_url > -1:
			var length = end_url - start_url
			data['url'] = raw_data.substr(start_url,length)
		if start_image > -1 and end_image > -1:
			var length = end_image - start_image
			data['image'] = raw_data.substr(start_image,length)
		return data

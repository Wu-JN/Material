extends SceneTree

## Headless 静态与场景 VFX 规范检查器（供 tools/verify.ps1 调用）
## 参数：
##   --strict            将 WARN 升级为失败（退出码 1）
##   --target <prefix>   仅检查 res://<prefix>/ 下的文件（如 --target common）

const EXCLUDED_DIRS: Array[String] = [".git", ".godot", ".agents", "tools", "docs", "records"]
const MAX_SCRIPT_LINES: int = 500
const PARTICLE_BUDGET: int = 4000

var _strict: bool = false
var _target_prefix: String = ""
var _fails: Array[String] = []
var _warns: Array[String] = []

var _re_block_comment: RegEx = RegEx.new()
var _re_line_comment: RegEx = RegEx.new()
var _re_bare_time: RegEx = RegEx.new()
var _re_pool_class: RegEx = RegEx.new()


func _initialize() -> void:
	_re_block_comment.compile("(?s)/\\*.*?\\*/")
	_re_line_comment.compile("//[^\\n]*")
	_re_bare_time.compile("\\bTIME\\b")
	_re_pool_class.compile("(?m)^\\s*class_name\\s+VFXPool\\b")

	var args: PackedStringArray = OS.get_cmdline_user_args()
	var i: int = 0
	while i < args.size():
		if args[i] == "--strict":
			_strict = true
		elif args[i] == "--target":
			i += 1
			if i < args.size():
				_target_prefix = args[i].replace("\\", "/").trim_prefix("res://").trim_prefix("/").trim_suffix("/")
		i += 1

	var files: Array[String] = []
	_collect_files("res://", files)
	files.sort()

	for path in files:
		if not _matches_target(path):
			continue
		if path.ends_with(".gd"):
			_lint_script(path)
		elif path.ends_with(".gdshader") or path.ends_with(".gdshaderinc"):
			_lint_shader(path)
		elif path.ends_with(".tscn"):
			_lint_scene(path)

	for msg in _fails:
		print("  LINT FAIL: ", msg)
	for msg in _warns:
		print("  LINT WARN: ", msg)

	var mode_tag: String = "STRICT" if _strict else "WARN-ONLY"
	var scope_tag: String = _target_prefix if not _target_prefix.is_empty() else "all"
	print("  VFX LINT [%s | scope=%s]: %d fail, %d warn" % [mode_tag, scope_tag, _fails.size(), _warns.size()])

	if not _fails.is_empty() or (_strict and not _warns.is_empty()):
		quit(1)
	else:
		quit(0)


func _matches_target(res_path: String) -> bool:
	if _target_prefix.is_empty():
		return true
	var rel: String = res_path.trim_prefix("res://")
	return rel == _target_prefix or rel.begins_with(_target_prefix + "/")


func _collect_files(dir_path: String, out: Array[String]) -> void:
	var da: DirAccess = DirAccess.open(dir_path)
	if da == null:
		return
	da.list_dir_begin()
	var name: String = da.get_next()
	while not name.is_empty():
		if name == "." or name == "..":
			name = da.get_next()
			continue
		var full: String = (dir_path + name) if dir_path.ends_with("/") else (dir_path + "/" + name)
		if da.current_is_dir():
			if dir_path != "res://" or not (name in EXCLUDED_DIRS):
				if not (name in EXCLUDED_DIRS):
					_collect_files(full, out)
		else:
			if name.ends_with(".gd") or name.ends_with(".gdshader") or name.ends_with(".gdshaderinc") or name.ends_with(".tscn"):
				out.append(full)
		name = da.get_next()
	da.list_dir_end()


func _lint_script(path: String) -> void:
	var text: String = FileAccess.get_file_as_string(path)
	var line_count: int = text.split("\n").size()
	if text.ends_with("\n"):
		line_count = maxi(0, line_count - 1)
	if line_count > MAX_SCRIPT_LINES:
		_warns.append("%s: %d lines (exceeds %d-line guideline)" % [path, line_count, MAX_SCRIPT_LINES])
	if path == "res://common/vfx_pool.gd" and _re_pool_class.search(text) != null:
		_fails.append("%s: must NOT declare class_name VFXPool (conflicts with Autoload)" % path)


func _lint_shader(path: String) -> void:
	var text: String = FileAccess.get_file_as_string(path)
	var bare: String = _re_block_comment.sub(text, "", true)
	bare = _re_line_comment.sub(bare, "", true)
	if _re_bare_time.search(bare) != null:
		_warns.append("%s: reads built-in TIME (use explicit anim_time uniform for hit-stop & determinism)" % path)


func _lint_scene(path: String) -> void:
	var text: String = FileAccess.get_file_as_string(path)
	var lines: PackedStringArray = text.split("\n")

	# Track ext_resource IDs pointing to screen_vfx_layer.tscn
	var screen_vfx_ext_ids: Array[String] = []
	var cur_name: String = ""
	var cur_type: String = ""
	var cur_parent: String = ""
	var cur_instance_id: String = ""
	var cur_fixed_seed: bool = false
	var cur_amount: int = 8
	var total_particles: int = 0
	var subviewport_paths: Array[String] = []
	var nodes_snapshot: Array[Dictionary] = []

	var flush_node: Callable = func() -> void:
		if cur_name.is_empty():
			return
		var full_path: String = cur_name if cur_parent.is_empty() else (cur_name if cur_parent == "." else cur_parent + "/" + cur_name)
		if cur_type == "SubViewport":
			subviewport_paths.append(full_path)
		if cur_type == "GPUParticles2D":
			total_particles += cur_amount
			if not cur_fixed_seed:
				_warns.append("%s [%s]: GPUParticles2D missing use_fixed_seed = true" % [path, full_path])
		nodes_snapshot.append({
			"full_path": full_path,
			"parent": cur_parent,
			"type": cur_type,
			"instance_id": cur_instance_id,
		})

	for raw_line in lines:
		var line: String = raw_line.strip_edges()
		if line.begins_with("[ext_resource ") and line.contains("screen_vfx_layer.tscn"):
			var id_start: int = line.find("id=\"")
			if id_start >= 0:
				var id_end: int = line.find("\"", id_start + 4)
				if id_end > id_start + 4:
					screen_vfx_ext_ids.append(line.substr(id_start + 4, id_end - id_start - 4))
		elif line.begins_with("[node "):
			flush_node.call()
			cur_name = _extract_attr(line, "name")
			cur_type = _extract_attr(line, "type")
			cur_parent = _extract_attr(line, "parent")
			var inst_val: String = _extract_attr(line, "instance")
			cur_instance_id = ""
			if inst_val.begins_with("ExtResource(\"") and inst_val.ends_with("\")"):
				cur_instance_id = inst_val.substr(13, inst_val.length() - 15)
			cur_fixed_seed = false
			cur_amount = 8
		elif line.begins_with("["):
			flush_node.call()
			cur_name = ""
			cur_type = ""
			cur_parent = ""
			cur_instance_id = ""
		elif not cur_name.is_empty():
			if cur_type == "SubViewport" and line.begins_with("msaa_2d ="):
				var val: int = int(line.get_slice("=", 1).strip_edges())
				if val != Viewport.MSAA_DISABLED:
					_fails.append("%s [%s]: SubViewport msaa_2d=%d (must be 0 / MSAA_DISABLED)" % [path, cur_name, val])
			elif cur_type in ["Sprite2D", "AnimatedSprite2D", "ColorRect", "TextureRect"] and line.begins_with("texture_filter ="):
				var tf: int = int(line.get_slice("=", 1).strip_edges())
				if tf in [2, 4, 6]:
					_fails.append("%s [%s]: %s texture_filter=%d uses Linear filtering (lock to Nearest)" % [path, cur_name, cur_type, tf])
			elif cur_type == "GPUParticles2D":
				if line.begins_with("use_fixed_seed ="):
					cur_fixed_seed = line.get_slice("=", 1).strip_edges() == "true"
				elif line.begins_with("amount ="):
					cur_amount = int(line.get_slice("=", 1).strip_edges())

	flush_node.call()

	if total_particles > PARTICLE_BUDGET:
		_warns.append("%s: total GPUParticles2D amount=%d exceeds budget %d" % [path, total_particles, PARTICLE_BUDGET])

	for info in nodes_snapshot:
		var inst_id: String = String(info["instance_id"])
		if inst_id.is_empty() or not (inst_id in screen_vfx_ext_ids):
			continue
		var p_path: String = String(info["parent"])
		for sv_path in subviewport_paths:
			if p_path == sv_path or p_path.begins_with(sv_path + "/"):
				_fails.append("%s [%s]: ScreenVFXLayer must NOT be nested inside SubViewport [%s]" % [path, String(info["full_path"]), sv_path])


static func _extract_attr(header: String, key: String) -> String:
	var needle: String = key + "=\""
	var start: int = header.find(needle)
	if start < 0:
		return ""
	var val_start: int = start + needle.length()
	var end: int = header.find("\"", val_start)
	if end < 0:
		return ""
	return header.substr(val_start, end - val_start)

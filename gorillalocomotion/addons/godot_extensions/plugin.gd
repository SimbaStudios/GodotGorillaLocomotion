@tool
extends EditorPlugin

# ─── File Import (FileSystem context menu) ───────────────────────────────────
var _ctx_menu
var _scan_timer: Timer

# ─── Custom node names ────────────────────────────────────────────────────────
const AUTO_ENV_NODE_NAME  := "AutoEnvironment3D"
const AUTO_PRIM_NODE_NAME := "AutoPrimitive3D"

func _enter_tree() -> void:
	_ctx_menu = _FileImportMenu.new(self)
	add_context_menu_plugin(EditorContextMenuPlugin.CONTEXT_SLOT_FILESYSTEM, _ctx_menu)

	# Repeating timer used to auto-scan filesystem after imports
	_scan_timer = Timer.new()
	_scan_timer.wait_time = 1.0
	_scan_timer.one_shot = true
	_scan_timer.timeout.connect(_do_scan)
	add_child(_scan_timer)

	add_custom_type(
		AUTO_ENV_NODE_NAME,
		"Node3D",
		load("res://addons/godot_extensions/auto_environment_3d.gd"),
		load("res://addons/godot_extensions/icon_env.svg")
	)
	add_custom_type(
		AUTO_PRIM_NODE_NAME,
		"Node3D",
		load("res://addons/godot_extensions/auto_primitive_3d.gd"),
		load("res://addons/godot_extensions/icon_primitive.svg")
	)

func _exit_tree() -> void:
	if is_instance_valid(_ctx_menu):
		remove_context_menu_plugin(_ctx_menu)
	if is_instance_valid(_scan_timer):
		_scan_timer.queue_free()
	remove_custom_type(AUTO_ENV_NODE_NAME)
	remove_custom_type(AUTO_PRIM_NODE_NAME)

func _do_scan() -> void:
	EditorInterface.get_resource_filesystem().scan()

func queue_scan() -> void:
	# Debounce: restart the timer so rapid imports only trigger one scan
	if is_instance_valid(_scan_timer):
		_scan_timer.stop()
		_scan_timer.start()

# ─── File copy helpers ────────────────────────────────────────────────────────
func import_file(from_path: String, to_dir: String) -> void:
	var target := to_dir.path_join(from_path.get_file())
	DirAccess.copy_absolute(from_path, ProjectSettings.globalize_path(target))
	queue_scan()

func import_dir(from_path: String, to_dir: String) -> void:
	_copy_folder(from_path, to_dir)
	queue_scan()

func _copy_folder(from_path: String, to_path: String) -> void:
	var dir := DirAccess.open(from_path)
	if not dir:
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(to_path))
	dir.list_dir_begin()
	var fname := dir.get_next()
	while fname != "":
		if fname != "." and fname != "..":
			var src := from_path.path_join(fname)
			var dst := to_path.path_join(fname)
			if dir.current_is_dir():
				_copy_folder(src, dst)
			else:
				DirAccess.copy_absolute(src, ProjectSettings.globalize_path(dst))
		fname = dir.get_next()
	dir.list_dir_end()

# ─── FileSystem context menu ──────────────────────────────────────────────────
class _FileImportMenu extends EditorContextMenuPlugin:
	var _plugin: EditorPlugin
	var _current_dir := "res://"
	var _added := false

	func _init(plugin: EditorPlugin) -> void:
		_plugin = plugin

	func _popup_menu(paths: PackedStringArray) -> void:
		if _added:
			return
		_added = true
		if paths.size() > 0:
			var sel := paths[0]
			_current_dir = sel.get_base_dir() if "." in sel.get_file() else sel
		add_context_menu_item("Import Here", _on_import_pressed)
		# Use a one-shot Timer node instead of SceneTree timer to avoid type inference error
		var t := Timer.new()
		t.wait_time = 0.5
		t.one_shot = true
		_plugin.add_child(t)
		t.timeout.connect(func() -> void:
			_added = false
			t.queue_free()
		)
		t.start()

	func _on_import_pressed(_paths: PackedStringArray) -> void:
		var abs_dir := ProjectSettings.globalize_path(_current_dir)
		DisplayServer.file_dialog_show(
			"Import Into: " + _current_dir,
			abs_dir,
			"",
			false,
			DisplayServer.FILE_DIALOG_MODE_OPEN_ANY,
			PackedStringArray(["*"]),
			_on_native_selected
		)

	func _on_native_selected(status: bool, paths: PackedStringArray, _filter_idx: int) -> void:
		if not status or paths.is_empty():
			return
		for path in paths:
			if path.get_extension() == "":
				_plugin.import_dir(path, _current_dir)
			else:
				_plugin.import_file(path, _current_dir)

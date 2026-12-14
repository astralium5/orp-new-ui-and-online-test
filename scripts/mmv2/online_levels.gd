extends Control

@onready var current_scene = get_tree().current_scene
@onready var levelsContainer = $CenterContainer/VBoxContainer/OnlineLevelsList/VBoxContainer
@onready var statusLabel = $CenterContainer/VBoxContainer/Label
var request = 0
var level_button = preload("res://assets/prefabs/UI/mmv2/levelbutton.tscn")
var httpc = Httpc.new()
var page = 1
var downloading = false
var filterfeature = ""
var sort_by = ""
var searchquery = ""

const LEVELS_DIR := "user://levels/"


func _setstate(state) -> void:
	statusLabel.text = state
	pass


func _write_file(path: String, data) -> bool:
	var file = FileAccess.open(path, FileAccess.WRITE)
	if not file:
		return false
	if data is PackedByteArray:
		file.store_buffer(data)
	elif data is Dictionary or data is Array:
		file.store_string(JSON.stringify(data, "\t"))
	else:
		file.store_string(str(data))
	file.close()
	return true


func _playlevel(id: int, level_meta: Dictionary = {}) -> void:
	if downloading:
		return
	downloading = true

	var local_bin_path := LEVELS_DIR + "%d.bin" % id
	var local_json_path := LEVELS_DIR + "%d.json" % id
	var cache_dir := GameManager.customCacheFolder if "customCacheFolder" in GameManager and GameManager.customCacheFolder != "" else "user://customcache"
	if not cache_dir.ends_with("/"):
		cache_dir += "/"
	var cache_path := cache_dir + "%d.onlinecache" % id

	if not DirAccess.dir_exists_absolute(LEVELS_DIR):
		DirAccess.make_dir_recursive_absolute(LEVELS_DIR)
	if not DirAccess.dir_exists_absolute(cache_dir):
		DirAccess.make_dir_recursive_absolute(cache_dir)

	if FileAccess.file_exists(local_bin_path):
		print("Loading level %d from user://levels..." % id)
		if not FileAccess.file_exists(local_json_path) and not level_meta.is_empty():
			_write_file(local_json_path, level_meta)
		downloading = false
		current_scene.loadAndGotoGame(local_bin_path)
		return

	_setstate("Downloading level...")

	var result = await httpc.request(current_scene, "downloadlevel", false, [
		"id=" + str(id)
	])

	if not result or not result.success:
		_setstate("Download failed, level id is " + str(id) + ". playing anyway in 2 seconds.")
		await get_tree().create_timer(2.0).timeout
		if not is_inside_tree():
			return
		downloading = false
		current_scene.loadAndGotoGame(local_bin_path if GameManager.autodownload else cache_path)
		return

	var payload = result.data
	var level_payload = payload
	var json_data = level_meta

	if payload is Dictionary:
		var bin_data = payload.get("bin", payload.get("binary", payload.get("data", null)))
		json_data = payload.get("json", payload.get("meta", payload.get("metadata", level_meta)))
		if bin_data != null:
			if bin_data is String and bin_data.is_valid_base64():
				level_payload = Marshalls.base64_to_raw(bin_data)
			else:
				level_payload = bin_data

	if GameManager.autodownload:
		var wrote_bin := _write_file(local_bin_path, level_payload)
		if json_data != null and (not (json_data is Dictionary) or not json_data.is_empty()):
			_write_file(local_json_path, json_data)

		if wrote_bin:
			_setstate("Download complete!")
			downloading = false
			current_scene.loadAndGotoGame(local_bin_path)
		else:
			_setstate("Download failed, level id is " + str(id) + ". playing anyway in 2 seconds.")
			await get_tree().create_timer(2.0).timeout
			if not is_inside_tree():
				return
			downloading = false
			current_scene.loadAndGotoGame(local_bin_path)
		return

	var wrote_cache := _write_file(cache_path, level_payload)
	if wrote_cache:
		_setstate("Loaded to cache!")
		downloading = false
		current_scene.loadAndGotoGame(cache_path)
	else:
		_setstate("Cache write failed, level id is " + str(id) + ". playing anyway in 2 seconds.")
		await get_tree().create_timer(2.0).timeout
		if not is_inside_tree():
			return
		downloading = false
		current_scene.loadAndGotoGame(cache_path)

func _launch_level_file(file_path: String) -> void:
	print("Launching level file from: ", file_path)


func _putresults(results) -> void:
	for level in results:
		var newLevelButton = level_button.instantiate()
		levelsContainer.add_child(newLevelButton)
		var diff_color = Color(current_scene.getColorOfDifficulty(str(int(level.difficulty))))
		newLevelButton.setup(level.title, level.author_name, str(int(level.difficulty)), diff_color, level.downloads, level.featured)
		var meta = {
			"id": level.id,
			"ObbyName": level.title,
			"Creator": level.author_name,
			"Difficulty": str(int(level.difficulty)),
			"Downloads": level.downloads,
			"Featured": level.featured
		}
		newLevelButton.leftclick.connect(func():
			_playlevel(level.id, meta)
		)
	pass


func _search(query=searchquery, pagesearch=page, featured=filterfeature, order=sort_by) -> void:
	_setstate("Loading...")

	for thing in levelsContainer.get_children():
		thing.queue_free()

	var result = await httpc.request(current_scene, "getlevelsv2", false, [
		"q=" + str(query),
		"f=" + str(featured),
		"o=" + str(order),
		"p=" + str(pagesearch)
	])
	if result.success:
		_setstate("%d results, page %d" % [len(result.data.data), page])
		_putresults(result.data.data)


func onSwitch() -> void:
	_search()
	pass


func _on_back_pressed() -> void:
	current_scene.switchToScreen("Online")
	pass # Replace with function body.
func _on_forward_pressed() -> void:
	page+=1
	_search()


func _on_prev_page_pressed() -> void:
	if page > 0:
		page -= 1
		_search()

func _on_refresh_button_pressed() -> void:
	_search()


func _on_filter_featured_pressed() -> void:
	if filterfeature == "":
		$CenterContainer/VBoxContainer/HBoxContainer/FilterFeatured.modulate = Color.GOLD
		filterfeature = "1"
	elif filterfeature == "1":
		$CenterContainer/VBoxContainer/HBoxContainer/FilterFeatured.modulate = Color.GRAY
		filterfeature = "0"
	elif filterfeature == "0":
		$CenterContainer/VBoxContainer/HBoxContainer/FilterFeatured.modulate = Color.WHITE
		filterfeature = ""

	_search()


func _on_clear_pressed() -> void:
	$CenterContainer/VBoxContainer/HBoxContainer/LineEdit.text = ""

func _on_option_button_item_selected(index: int) -> void:
	match index:
		0:
			sort_by = "votes"
		1:
			sort_by = "downloads"
		2:
			sort_by = "id"
	_search()


func _on_line_edit_text_submitted(new_text: String) -> void:
	searchquery = new_text
	_search()

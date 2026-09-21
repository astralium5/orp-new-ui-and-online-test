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
func _setstate(state) -> void:
	statusLabel.text = state
	pass


func _playlevel(id: int) -> void:
	if downloading: return
	downloading = true
	var cache_dir = "user://customcache/"
	var path = cache_dir + "%d.onlinecache" % id
	
	if not DirAccess.dir_exists_absolute(cache_dir):
		DirAccess.make_dir_recursive_absolute(cache_dir)
	
	# 1. Use local cache if present
	if FileAccess.file_exists(path):
		print("Loading level %d from local cache..." % id)
		current_scene.loadAndGotoGame(path)
		return
	
	_setstate("Downloading level...")
	
	var result = await httpc.request(current_scene, "downloadlevel", false, [
		"id=" + str(id)
	])
	
	if not result or not result.success:
		_setstate("Failed to download level.")
		return
	
	var cachefile = FileAccess.open(path, FileAccess.WRITE)
	if cachefile:
		if result.data is PackedByteArray:
			cachefile.store_buffer(result.data)
		else:
			cachefile.store_string(str(result.data))
		cachefile.close()
		
		_setstate("Download complete!")
		current_scene.loadAndGotoGame(path)
	else:
		_setstate("Error writing cache file to disk.")
	downloading = false


func _launch_level_file(file_path: String) -> void:
	# Add your logic to parse the file and transition scenes here
	print("Launching level file from: ", file_path)


func _putresults(results) -> void:
	for level in results:
		var newLevelButton = level_button.instantiate()
		levelsContainer.add_child(newLevelButton)
		var diff_color = Color(current_scene.getColorOfDifficulty(str(int(level.difficulty))))
		newLevelButton.setup(level.title, level.author_name, str(int(level.difficulty)), diff_color, level.downloads, level.featured)
		newLevelButton.leftclick.connect(func():
			_playlevel(level.id)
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

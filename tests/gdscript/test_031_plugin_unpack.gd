extends AutoworkTest
## Small ZIP files built by hand, most of them ones that no honest tool would write.

const Wizard = preload("res://scripts/gdscript/connect_games_wizard.gd")
const F := "addons/blazium_games/"
const CFG := [F + "plugin.cfg", "[plugin]\n"]


func test_031_plugin_goes_into_its_own_folder_only() -> void:
	var root := _project()
	var project := root.path_join("project")
	var text := "extends Node\n".repeat(200)
	assert_eq(_unpack(root, [["LICENSE", "plugin licence"], CFG, [F + "sub/a.gd", text], [F + "empty.txt", ""],
		["project.godot", "replaced"], ["../escape.txt", "x"], ["/escape.txt", "x"], ["C:/escape.txt", "x"], ["README.md", "x"]]), "", "installed")
	assert_eq(_read(project, F + "plugin.cfg"), CFG[1], "stored file")
	assert_eq(_read(project, F + "sub/a.gd"), text, "packed file")
	assert_true(FileAccess.file_exists(project.path_join(F + "empty.txt")), "empty file")
	assert_eq(_read(project, F + "LICENSE"), "plugin licence", "the licence of the plugin stays with the plugin")
	assert_eq(_read(project, "LICENSE"), "mine", "the licence of the project is kept")
	assert_eq(_read(project, "project.godot"), "mine", "the project is kept")
	assert_eq(Array(DirAccess.get_files_at(project)), ["LICENSE", "project.godot"], "nothing else in the project")
	assert_eq(Array(DirAccess.get_files_at(root)), ["plugin.zip"], "nothing beside the project")


func test_031_odd_archives_change_nothing() -> void:
	var many := [CFG]
	for i in Wizard.PLUGIN_MAX_FILES:
		many.append([F + "f%d" % i, ""])
	var cases := {
		"parent folder": [[F + "../../project.godot", "x"]],
		"parent folder with backslashes": [[F + "..\\..\\project.godot", "x"]],
		"second stream": [[F + "a.gd:hidden", "x"]],
		"device": [[F + "nul.txt", "x"]],
		"dot at the end": [[F + "a.", "x"]],
		"same name twice": [[F + "a.gd", "1"], [F + "A.gd", "2"]],
		# Not packed: for packed data the engine logs an error, which Autowork counts as a failure.
		"larger than it says": [[F + "a.gd", "x".repeat(500), 5]],
		"smaller than it says": [[F + "a.gd", "x", 5000]],
		"huge": [[F + "a.gd", "x", 2000 * 1024 * 1024]],
		"many files": many.slice(1),
	}
	for name in cases:
		var root := _project()
		assert_true(_unpack(root, [CFG] + cases[name]).contains("None of it was installed"), name + " is refused")
		assert_eq(Array(DirAccess.get_directories_at(root.path_join("project"))), [], name + " leaves no folder")
		assert_eq(_read(root.path_join("project"), "project.godot"), "mine", name + " leaves the project")
	assert_true(_unpack(_project(), [["a.txt", "x"]]).contains("None of it was installed"), "an archive without the plugin")
	var cut := _project()
	_zip(cut.path_join("plugin.zip"), [CFG])
	var bytes := FileAccess.get_file_as_bytes(cut.path_join("plugin.zip"))
	FileAccess.open(cut.path_join("plugin.zip"), FileAccess.WRITE).store_buffer(bytes.slice(0, bytes.size() - 30))
	assert_true(Wizard._unpack_plugin(cut.path_join("plugin.zip"), cut.path_join("project")).contains("None of it was installed"), "a cut-off archive")


func _project() -> String:
	var root := OS.get_user_data_dir().path_join("unpack-%s" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(root.path_join("project"))
	for name in ["LICENSE", "project.godot"]:
		FileAccess.open(root.path_join("project").path_join(name), FileAccess.WRITE).store_string("mine")
	return root


func _read(folder: String, name: String) -> String:
	return FileAccess.get_file_as_string(folder.path_join(name))


func _unpack(root: String, files: Array) -> String:
	_zip(root.path_join("plugin.zip"), files)
	return Wizard._unpack_plugin(root.path_join("plugin.zip"), root.path_join("project"))


## Each file is [name, text, claimed size]. Files of more than 1000 bytes are packed.
func _zip(path: String, files: Array) -> void:
	var out := StreamPeerBuffer.new()
	var list := StreamPeerBuffer.new()
	for item in files:
		var name := str(item[0]).to_utf8_buffer()
		var body := str(item[1]).to_utf8_buffer()
		var size: int = item[2] if item.size() > 2 else body.size()
		var method := 8 if body.size() > 1000 else 0
		var checksum := PackedByteArray([0, 0, 0, 0])
		if method == 8:
			var gzip := body.compress(FileAccess.COMPRESSION_GZIP)
			checksum = gzip.slice(gzip.size() - 8, gzip.size() - 4)
			body = gzip.slice(10, gzip.size() - 8)
		var at := out.get_position()
		out.put_u32(0x04034b50)
		list.put_u32(0x02014b50)
		list.put_u16(20)
		for peer in [out, list]:
			peer.put_u16(20)
			peer.put_u16(0x0800)
			peer.put_u16(method)
			peer.put_u32(0x00210000)
			peer.put_data(checksum)
			peer.put_u32(body.size())
			peer.put_u32(size)
			peer.put_u16(name.size())
			peer.put_u16(0)
		list.put_data(PackedByteArray([0, 0, 0, 0, 0, 0, 0, 0, 0, 0]))
		list.put_u32(at)
		out.put_data(name)
		out.put_data(body)
		list.put_data(name)
	var start := out.get_position()
	out.put_data(list.data_array)
	out.put_u32(0x06054b50)
	out.put_u32(0)
	out.put_u16(files.size())
	out.put_u16(files.size())
	out.put_u32(list.get_size())
	out.put_u32(start)
	out.put_u16(0)
	FileAccess.open(path, FileAccess.WRITE).store_buffer(out.data_array)

extends AutoworkTest
## Templates page logic: titles, tags, descriptions, catalog sanitizing, folder checks.

const HubStarters = preload("res://scripts/gdscript/hub_starters.gd")


func test_018_display_titles() -> void:
	assert_eq(HubStarters.display_title("template_2d_platformer"), "Platformer")
	assert_eq(HubStarters.display_title("template_3d_fps_movement"), "FPS Movement")
	assert_eq(HubStarters.display_title("template_3d_lan"), "LAN")
	assert_eq(HubStarters.display_title("template_ios"), "iOS")
	assert_eq(HubStarters.display_title("template_android"), "Android")
	assert_eq(HubStarters.display_title("template_platform_menu"), "Platform Menu")
	assert_eq(HubStarters.display_title("template_3d_coop"), "Co-op")
	assert_eq(HubStarters.display_title("template_2d_empty"), "Blank 2D Project")
	assert_eq(HubStarters.display_title("template_3d_empty"), "Blank 3D Project")
	assert_eq(HubStarters.display_title("template_2d_push_puzzle"), "Push Puzzle")
	assert_eq(HubStarters.display_title("template_"), "Template")


func test_018_tags() -> void:
	assert_eq(HubStarters.tags_for("template_2d_platformer"), PackedStringArray(["2D"]))
	assert_eq(HubStarters.tags_for("template_3d_racing"), PackedStringArray(["3D"]))
	assert_eq(HubStarters.tags_for("template_android"), PackedStringArray(["Mobile"]))
	assert_eq(HubStarters.tags_for("template_ios"), PackedStringArray(["Mobile"]))
	assert_eq(HubStarters.tags_for("template_web"), PackedStringArray(["Web"]))
	assert_eq(HubStarters.tags_for("template_platform_menu"), PackedStringArray(["Mobile", "Web"]))
	assert_eq(HubStarters.tags_for("template_3d_lan"), PackedStringArray(["3D", "Multiplayer"]))
	assert_eq(HubStarters.tags_for("something_else"), PackedStringArray())


func test_018_split_description() -> void:
	var d := HubStarters.split_description("Run and jump one level. Next: `scenes/span.tscn`.")
	assert_eq(d["summary"], "Run and jump one level.")
	assert_eq(d["start_at"], "scenes/span.tscn")
	d = HubStarters.split_description("No next line here.")
	assert_eq(d["summary"], "No next line here.")
	assert_eq(d["start_at"], "")
	d = HubStarters.split_description("Bad path. Next: `../../etc/passwd`.")
	assert_eq(d["start_at"], "", "path traversal dropped")
	d = HubStarters.split_description("Uses `code` words. Next: `C:/x.tscn`.")
	assert_eq(d["summary"], "Uses code words.")
	assert_eq(d["start_at"], "", "absolute path dropped")


func test_018_starter_name_validation() -> void:
	assert_true(HubStarters.is_valid_starter_name("template_2d_platformer"))
	assert_true(HubStarters.is_valid_starter_name("my-starter"))
	assert_false(HubStarters.is_valid_starter_name(""))
	assert_false(HubStarters.is_valid_starter_name("--dir"), "no flag injection")
	assert_false(HubStarters.is_valid_starter_name("a b"))
	assert_false(HubStarters.is_valid_starter_name("../x"))
	assert_false(HubStarters.is_valid_starter_name("Template"))


func test_018_media_urls() -> void:
	var png := PackedStringArray([".png"])
	assert_true(HubStarters.is_allowed_media_url("https://cdn.blazium.app/starters/0.1.0/template_2d_platformer/screenshot.png", png))
	assert_false(HubStarters.is_allowed_media_url("http://cdn.blazium.app/starters/0.1.0/a/s.png", png), "http rejected")
	assert_false(HubStarters.is_allowed_media_url("https://evil.example/starters/a.png", png), "other host rejected")
	assert_false(HubStarters.is_allowed_media_url("https://cdn.blazium.app/articles/a.png", png), "outside /starters/")
	assert_false(HubStarters.is_allowed_media_url("https://cdn.blazium.app/starters/a.jpg", png), "wrong extension")
	assert_false(HubStarters.is_allowed_media_url("https://cdn.blazium.app/starters/../x.png", png), "traversal")
	assert_true(HubStarters.is_allowed_media_url("https://cdn.blazium.app/starters/0.1.0/a/v.mp4", PackedStringArray([".mp4"])))
	assert_true(HubStarters.is_allowed_github_url("https://github.com/blazium-games/template_2d_empty"))
	assert_false(HubStarters.is_allowed_github_url("https://gitlab.com/x/y"))
	assert_false(HubStarters.is_allowed_github_url("javascript:alert(1)"))


func test_018_parse_catalog() -> void:
	var data := {
		"latest": "0.1.0",
		"starters": [
			{
				"name": "template_2d_platformer",
				"description": "Run and jump. Next: `scenes/span.tscn`.",
				"github": "https://github.com/blazium-games/template_2d_platformer",
				"screenshot": "https://cdn.blazium.app/starters/0.1.0/template_2d_platformer/screenshot.png",
				"video": "https://cdn.blazium.app/starters/0.1.0/template_2d_platformer/preview.mp4",
				"size": 18000,
			},
			{"name": "template_3d_basic", "description": "One camera.", "github": "http://insecure", "screenshot": "https://evil.example/x.png"},
			{"name": "template_2d_platformer", "description": "duplicate"},
			{"name": "BAD NAME"},
			"not a dict",
		],
	}
	var entries := HubStarters.parse_catalog(data)
	assert_eq(entries.size(), 2)
	var a: Dictionary = entries[0]
	assert_eq(a["title"], "Platformer")
	assert_eq(a["start_at"], "scenes/span.tscn")
	assert_eq(a["size"], 18000)
	assert_true(str(a["screenshot"]).ends_with("screenshot.png"))
	assert_true(str(a["video"]).ends_with("preview.mp4"))
	var b: Dictionary = entries[1]
	assert_eq(b["github"], "", "insecure github link dropped")
	assert_eq(b["screenshot"], "", "off-CDN screenshot dropped")
	assert_eq(b["video"], "", "missing video is empty")
	assert_eq(HubStarters.parse_catalog(null), [])
	assert_eq(HubStarters.parse_catalog({"starters": "nope"}), [])


func test_018_filters() -> void:
	var entries := HubStarters.parse_catalog({"starters": [
		{"name": "template_2d_platformer", "description": "Run and jump."},
		{"name": "template_3d_racing", "description": "Drive one oval."},
		{"name": "template_web", "description": "A blank page root."},
	]})
	assert_eq(HubStarters.filter_entries(entries, HubStarters.CATEGORY_ALL, "").size(), 3)
	assert_eq(HubStarters.filter_entries(entries, HubStarters.CATEGORY_2D, "").size(), 1)
	assert_eq(HubStarters.filter_entries(entries, HubStarters.CATEGORY_3D, "").size(), 1)
	assert_eq(HubStarters.filter_entries(entries, HubStarters.CATEGORY_MOBILE_WEB, "").size(), 1)
	assert_eq(HubStarters.filter_entries(entries, HubStarters.CATEGORY_ALL, "oval").size(), 1)
	assert_eq(HubStarters.filter_entries(entries, HubStarters.CATEGORY_ALL, "RACING 3d").size(), 1)
	assert_eq(HubStarters.filter_entries(entries, HubStarters.CATEGORY_2D, "oval").size(), 0)


func test_018_project_names() -> void:
	assert_eq(HubStarters.project_name_problem("My Game"), "")
	assert_ne(HubStarters.project_name_problem(""), "")
	assert_ne(HubStarters.project_name_problem("   "), "")
	assert_ne(HubStarters.project_name_problem("a/b"), "")
	assert_ne(HubStarters.project_name_problem("what?"), "")
	assert_ne(HubStarters.project_name_problem("con"), "", "reserved Windows name")
	assert_ne(HubStarters.project_name_problem("trailing."), "")
	assert_ne(HubStarters.project_name_problem("x".repeat(101)), "")
	assert_eq(HubStarters.default_project_name({"title": "Platformer"}), "My Platformer")
	assert_eq(HubStarters.default_project_name({"title": "Blank 2D Project", "tags": PackedStringArray(["2D"])}), "My 2D Game")
	assert_eq(HubStarters.target_dir("C:/Games", " Space Run "), "C:/Games/Space Run")
	assert_eq(HubStarters.target_dir("", "x"), "")


func test_018_location_problem() -> void:
	var dir := DirAccess.create_temp("hub_starters_")
	assert_true(dir != null, "temp dir")
	var parent: String = dir.get_current_dir()
	assert_eq(HubStarters.location_problem(parent, "Fresh"), "", "new folder is fine")
	DirAccess.make_dir_absolute(parent.path_join("Empty One"))
	assert_eq(HubStarters.location_problem(parent, "Empty One"), "", "existing empty folder is fine")
	DirAccess.make_dir_absolute(parent.path_join("Taken"))
	var f := FileAccess.open(parent.path_join("Taken").path_join("file.txt"), FileAccess.WRITE)
	f.store_string("x")
	f.close()
	assert_ne(HubStarters.location_problem(parent, "Taken"), "", "non-empty folder rejected")
	assert_eq(HubStarters.unique_project_name(parent, "Taken"), "Taken 2")
	assert_eq(HubStarters.unique_project_name(parent, "Fresh"), "Fresh")
	assert_ne(HubStarters.location_problem("", "Fresh"), "", "missing parent rejected")
	assert_ne(HubStarters.location_problem("relative/path", "Fresh"), "", "relative parent rejected")
	assert_ne(HubStarters.location_problem(parent, ""), "", "empty name rejected")
	DirAccess.remove_absolute(parent.path_join("Taken").path_join("file.txt"))
	DirAccess.remove_absolute(parent.path_join("Taken"))
	DirAccess.remove_absolute(parent.path_join("Empty One"))
	DirAccess.remove_absolute(parent)


func test_018_with_project_name() -> void:
	var src := "[application]\n\nconfig/name=\"template_2d_platformer\"\nrun/main_scene=\"res://a.tscn\"\n"
	var out := HubStarters.with_project_name(src, "Space \"Run\"")
	assert_true(out.contains("config/name=\"Space 'Run'\""), "name replaced and quotes made safe")
	assert_true(out.contains("run/main_scene"), "other keys kept")
	var no_name := "[application]\nrun/main_scene=\"res://a.tscn\"\n"
	assert_true(HubStarters.with_project_name(no_name, "X").contains("config/name=\"X\""), "name inserted")
	assert_eq(HubStarters.with_project_name("no sections", "X"), "no sections")


func test_018_thumb_helpers() -> void:
	var p := HubStarters.thumb_cache_path("https://cdn.blazium.app/starters/a.png")
	assert_true(p.begins_with(HubStarters.THUMB_CACHE_DIR), "cache lives in user://")
	assert_true(p.ends_with(".png"))
	assert_eq(p, HubStarters.thumb_cache_path("https://cdn.blazium.app/starters/a.png"), "stable key")
	assert_true(HubStarters.is_png(PackedByteArray([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0])))
	assert_false(HubStarters.is_png(PackedByteArray([0xFF, 0xD8, 0xFF])), "jpeg rejected")
	assert_eq(HubStarters.human_size(18000), "18 KB")
	assert_eq(HubStarters.human_size(0), "")
	assert_eq(HubStarters.human_size(3 * 1024 * 1024), "3.0 MB")


func test_018_templates_page_wired() -> void:
	var main_src := FileAccess.get_file_as_string("res://scenes/main.tscn")
	var main_gd := FileAccess.get_file_as_string("res://scripts/gdscript/main.gd")
	assert_true(main_gd.contains("[Page.TEMPLATES, \"Templates\""), "Templates nav button")
	assert_true(main_src.contains("res://scenes/views/templates.tscn"), "Templates page in main")
	var view := FileAccess.get_file_as_string("res://scripts/gdscript/templates_view.gd")
	assert_true(view.contains("CdnClient.starters_catalog"), "catalog from the CDN client")
	assert_true(view.contains("HubCli.starters_download_async"), "download through blazium-cli")
	assert_true(view.contains("HubCli.projects_add_async"), "registers the new project")
	assert_true(view.contains("MediaCache.load_cached") and view.contains("MediaCache.fetch"), "cached thumbnails")
	assert_eq(CdnClient.starters_catalog_path(), "/starters/starters.json")
	assert_true(ResourceLoader.load("res://scenes/views/templates.tscn") != null, "templates scene loads")


func test_018_header_field() -> void:
	var base := "https://cdn.blazium.app/starters/0.1.0/template_2d_platformer/"
	var entries := HubStarters.parse_catalog({"starters": [
		{"name": "template_2d_platformer", "header": base + "header.png", "screenshot": base + "screenshot.png"},
		{"name": "template_3d_racing", "header": "https://evil.example/starters/h.png"},
		{"name": "template_web", "header": base + "header.jpg"},
		{"name": "template_ios", "header": "http://cdn.blazium.app/starters/0.1.0/template_ios/header.png"},
	]})
	assert_eq(entries.size(), 4)
	assert_eq(entries[0]["header"], base + "header.png")
	assert_eq(entries[1]["header"], "", "off-CDN header dropped")
	assert_eq(entries[2]["header"], "", "non-PNG header dropped")
	assert_eq(entries[3]["header"], "", "http header dropped")
	assert_eq(HubStarters.media_urls(entries[0]), PackedStringArray([base + "header.png", base + "screenshot.png"]))
	assert_eq(HubStarters.media_urls(entries[1]), PackedStringArray())


func test_018_image_fallbacks() -> void:
	var e := {"header": "H", "screenshot": "S"}
	var both := {"H": true, "S": true}
	assert_eq(HubStarters.pick_card_image(e, both), "H", "card prefers header")
	assert_eq(HubStarters.pick_card_image(e, {"S": true}), "S", "card falls back to screenshot")
	assert_eq(HubStarters.pick_card_image(e, {}), "", "card placeholder")
	assert_eq(HubStarters.pick_card_image({}, both), "", "no media -> placeholder")
	assert_eq(HubStarters.pick_detail_images(e, both), {"banner": "H", "main": "S"})
	assert_eq(HubStarters.pick_detail_images(e, {"H": true}), {"banner": "", "main": "H"}, "header only -> main, no duplicate banner")
	assert_eq(HubStarters.pick_detail_images(e, {"S": true}), {"banner": "", "main": "S"})
	assert_eq(HubStarters.pick_detail_images(e, {}), {"banner": "", "main": ""}, "placeholder")
	assert_eq(HubStarters.pick_detail_images({"header": "", "screenshot": "S"}, both), {"banner": "", "main": "S"})

extends AutoworkTest
## Locale fills stay English. Aliases pick the catalog column.


func test_032_fills_stay_english() -> void:
	assert_eq(Locale.say("1 {0}", ["template"], [0]), "1 template")
	assert_eq(Locale.fmt("Downloads (%d)", [4]), "Downloads (4)")
	assert_eq(Locale.fmt("%s%%", ["12.5"]), "12.5%")
	assert_eq(Locale.fmt("Blazium %s%s", ["0.9.36", Locale.say(" (.NET)")]), "Blazium 0.9.36 (.NET)")
	assert_eq(Locale.glue([Locale.say("Stable"), " / ", Locale.say("Preview")]), "Stable / Preview")


func test_032_locale_aliases() -> void:
	assert_eq(Locale._resolve("fil"), "tl")
	assert_eq(Locale._resolve("zh-Hant"), "zh_TW")
	assert_eq(Locale._resolve("zh_HK"), "zh_TW")
	assert_eq(Locale._resolve("zh-Hans"), "zh_CN")
	assert_eq(Locale._resolve("zh"), "zh_CN")
	assert_eq(Locale._resolve("es"), "es_ES")
	assert_eq(Locale._resolve("pt"), "pt_BR")
	assert_eq(Locale._resolve("en"), "en")

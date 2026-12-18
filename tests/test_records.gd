extends SceneTree
## A10 save rules for the personal-records file (CHANGE-BRIEF.md "Save rules"):
## round trip, missing, corrupt (whole-file rejection), newer version (never
## overwritten), unwritable, temporary file then rename, and a test session
## writing nothing unless it sets a path. Reads only file bytes and the public
## Records API.
var failures := 0
var checks := 0
const DIR := "user://records_TEST_ONLY"

func _initialize() -> void: call_deferred("run")

func check(label: String, passed: bool, detail: Variant = "") -> void:
	checks += 1
	print(("PASS " if passed else "FAIL ") + label + ("" if str(detail).is_empty() else "  " + str(detail)))
	if not passed: failures += 1

func clean() -> void:
	var dir := DirAccess.open(DIR)
	if dir == null: return
	for f in dir.get_files(): dir.remove(f)

func put(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()

func run() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	clean()
	var file := DIR.path_join("records.json")

	# 0. A test session writes nothing unless it sets a path.
	Records.path = ""
	Records.reset()
	check("path is empty by default in a test session", Records.path.is_empty())
	check("record with no path changes memory but writes nothing", not Records.record_depth("mine", 7) and Records.best("mine") == 7)
	check("load with no path reports off", Records.load_file() == "off")

	# 1. Missing file.
	Records.path = file
	check("missing file loads as empty, no warning", Records.load_file() == "missing" and Records.deepest.is_empty() and Records.warning.is_empty())

	# 2. Round trip.
	check("a new record is written", Records.record_depth("mine", 12) and FileAccess.file_exists(file))
	check("a shallower floor is not a record", not Records.record_depth("mine", 5) and Records.best("mine") == 12)
	Records.record_depth("snow", 3)
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(file))
	check("file holds version 1 and both regions", parsed is Dictionary and int(parsed.version) == 1 and int(parsed.deepest.mine) == 12 and int(parsed.deepest.snow) == 3, parsed)
	Records.reset()
	check("reload restores the records", Records.load_file() == "ok" and Records.best("mine") == 12 and Records.best("snow") == 3)
	check("no .tmp left after a write", not FileAccess.file_exists(file + ".tmp"))
	check("the previous copy is kept as .bak", FileAccess.file_exists(file + ".bak"))

	# 3. Corrupt: not JSON.
	put(file, "{ this is not json")
	Records.reset()
	check("garbage is corrupt, records empty, warning set", Records.load_file() == "corrupt" and Records.deepest.is_empty() and not Records.warning.is_empty())
	check("the game can still record", Records.record_depth("city", 4))
	check("the bad file was copied to .corrupt first", FileAccess.get_file_as_string(file + ".corrupt") == "{ this is not json")
	check("and the new file is valid", JSON.parse_string(FileAccess.get_file_as_string(file)) is Dictionary)

	# 4. Corrupt: half valid → the whole file is rejected, nothing live changes.
	clean()
	put(file, "{\"version\": 1, \"deepest\": {\"mine\": 9, \"city\": \"deep\"}}")
	Records.deepest = {"siracusa": 2}
	check("one bad field rejects the whole file", Records.load_file() == "corrupt")
	check("no field of the half-valid file reached live state", Records.deepest == {"siracusa": 2}, Records.deepest)
	put(file, "{\"version\": 1, \"deepest\": {\"atlantis\": 3}}")
	check("an unknown region is corrupt", Records.load_file() == "corrupt")
	put(file, "{\"version\": 1, \"deepest\": {\"mine\": 0}}")
	check("a depth out of range is corrupt", Records.load_file() == "corrupt")
	put(file, "{\"deepest\": {\"mine\": 3}}")
	check("a missing version is corrupt", Records.load_file() == "corrupt")
	put(file, "[1, 2, 3]")
	check("a JSON array is corrupt", Records.load_file() == "corrupt")

	# 5. Newer version: read first, never overwritten.
	clean()
	var newer := "{\"version\": 2, \"deepest\": {\"mine\": \"whatever a later game stores\"}, \"extra\": true}"
	put(file, newer)
	Records.reset()
	check("version 2 is reported newer before its fields are read", Records.load_file() == "newer" and Records.read_only)
	check("a newer file still lets the game play (memory records)", not Records.record_depth("mine", 30) and Records.best("mine") == 30)
	check("the newer file's bytes are unchanged", FileAccess.get_file_as_string(file) == newer)
	check("no .tmp, no .bak, no .corrupt beside the newer file", not FileAccess.file_exists(file + ".tmp") and not FileAccess.file_exists(file + ".bak") and not FileAccess.file_exists(file + ".corrupt"))

	# 6. Unwritable: the folder does not exist, or the path is a folder.
	Records.path = DIR.path_join("no_such_folder/records.json")
	Records.reset()
	check("missing folder: write fails, warning, record kept in memory", not Records.record_depth("mine", 8) and not Records.warning.is_empty() and Records.best("mine") == 8)
	DirAccess.make_dir_recursive_absolute(DIR.path_join("a_folder.json"))
	Records.path = DIR.path_join("a_folder.json")
	Records.reset()
	check("path is a folder: write fails without crashing", not Records.record_depth("snow", 2) and Records.best("snow") == 2)
	DirAccess.remove_absolute(DIR.path_join("a_folder.json"))

	clean()
	DirAccess.remove_absolute(DIR)
	Records.path = ""
	Records.reset()
	print("DOWNFALL TEST_RECORDS: %d checks / %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)

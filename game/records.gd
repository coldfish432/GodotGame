class_name Records
extends RefCounted

## Personal records (Assignment 10): the deepest floor reached on each region's
## contracts, kept across all three save slots. The save rules were written
## before this code, in CHANGE-BRIEF.md "Save rules":
## - path injectable (`path`); empty until the real game sets it, so a test
##   session writes nothing unless the test sets a path;
## - JSON {"version": 1, "deepest": {region: int}}; version read first;
## - the whole file is validated before the live records change;
## - missing → empty; corrupt → warn, empty, the bad file copied to
##   .corrupt once before the first write; newer → warn, read-only (never
##   overwritten); unwritable → warn, keep playing;
## - writes go to .tmp, are read back, then renamed over (SaveSlots.write_text).

const VERSION := 1
const REGIONS := ["mine", "city", "snow", "siracusa"]
const MAX_DEPTH := 100000
const FILE_NAME := "records.json"

## Where the file lives; "" = nowhere (tests, the terminal, the ticker).
static var path := ""
## The live records: region id → deepest floor.
static var deepest := {}
## The last problem found, for the HUD notice and the tests; "" when none.
static var warning := ""
## True after a newer-version file: records still update in memory, never on disk.
static var read_only := false
static var _corrupt_pending := false

## The real game's path: beside the save slots (user:// or the moved folder).
static func default_path() -> String:
	return SaveSlots.folder.path_join(FILE_NAME)

static func reset() -> void:
	deepest = {}
	warning = ""
	read_only = false
	_corrupt_pending = false

## Reads `path`. Returns "ok", "missing", "corrupt", "newer" or "off".
## Live records change only when the whole file is valid ("ok").
static func load_file() -> String:
	warning = ""
	read_only = false
	_corrupt_pending = false
	if path.is_empty(): return "off"
	if not FileAccess.file_exists(path):
		deepest = {}
		return "missing"
	var text := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	if not parsed is Dictionary: return _corrupt("not a JSON object")
	# Version before any other field.
	var version: Variant = parsed.get("version")
	if not (version is float or version is int) or float(version) != floorf(float(version)): return _corrupt("version missing or not an integer")
	if int(version) > VERSION:
		read_only = true
		warning = "records.json version %d is newer than %d: kept read-only" % [int(version), VERSION]
		push_warning(warning)
		return "newer"
	if int(version) < 1: return _corrupt("version below 1")
	# The whole file is checked before anything live changes.
	var table: Variant = parsed.get("deepest")
	if not table is Dictionary: return _corrupt("deepest missing")
	var fresh := {}
	for key in table:
		var depth: Variant = table[key]
		if not str(key) in REGIONS: return _corrupt("unknown region %s" % str(key))
		if not (depth is float or depth is int) or float(depth) != floorf(float(depth)): return _corrupt("depth for %s is not an integer" % str(key))
		if int(depth) < 1 or int(depth) > MAX_DEPTH: return _corrupt("depth for %s out of range" % str(key))
		fresh[str(key)] = int(depth)
	deepest = fresh
	return "ok"

static func _corrupt(why: String) -> String:
	_corrupt_pending = true
	warning = "records.json is corrupt (%s): ignored" % why
	push_warning(warning)
	return "corrupt"

## A run reached `depth` in `region`: a new record is kept and written.
## Returns true when the file on disk now holds it.
static func record_depth(region: String, depth: int) -> bool:
	if not region in REGIONS or depth < 1: return false
	if depth <= int(deepest.get(region, 0)): return false
	deepest[region] = mini(depth, MAX_DEPTH)
	return save_file()

static func save_file() -> bool:
	if path.is_empty() or read_only: return false
	if _corrupt_pending and FileAccess.file_exists(path):
		var bad := FileAccess.get_file_as_bytes(path)
		var out := FileAccess.open(path + ".corrupt", FileAccess.WRITE)
		if out != null:
			out.store_buffer(bad)
			out.close()
	var text := JSON.stringify({"version": VERSION, "deepest": deepest}, "\t")
	if not SaveSlots.write_text(path, text):
		warning = "records.json could not be written: records kept in memory"
		push_warning(warning)
		return false
	_corrupt_pending = false
	return true

static func best(region: String) -> int:
	return int(deepest.get(region, 0))

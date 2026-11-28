class_name SaveSlots
extends RefCounted

## Three save slots (用户 2026-10-23: 最多三个存档，可以删除和开新存档).
## Slot 0 keeps the old single save's file, so that save is slot 1 now. The
## slot last played is settings.save_slot: the exchange terminal and ticker
## follow it.

const COUNT := 3
## Where the slots live; tests point it elsewhere.
static var folder := "user://"
## 用户 2026-11-25 存档能不能挪: a folder written in this file (one line, e.g.
## D:/CSYE 7370/downfall-saves) holds the slots and settings.cfg instead of user://.
const POINTER := "user://save_folder.txt"
static var moved := false

## Reads POINTER once: the slots (and settings.cfg) go to the folder it names.
static func configure() -> void:
	if moved or folder != "user://" or not FileAccess.file_exists(POINTER): return
	var dir := FileAccess.get_file_as_string(POINTER).strip_edges()
	if dir.is_empty() or DirAccess.make_dir_recursive_absolute(dir) != OK: return
	folder = dir
	moved = true

## settings.cfg: beside the slots once they are moved, else in user://.
static func settings_path() -> String:
	return folder.path_join("settings.cfg") if moved else "user://settings.cfg"

## Writes `text` to `path` without ever leaving it empty (用户 2026-11-25: a full
## disk wrote the save, its .bak and the market as 0 bytes): the .tmp is read
## back first, then the old file becomes .bak by a rename (no space needed).
static func write_text(path: String, text: String) -> bool:
	var file := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if file == null: return false
	file.store_string(text)
	file.close()
	return _swap_in(path, text.to_utf8_buffer().size())

static func write_var(path: String, value: Variant) -> bool:
	var file := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if file == null: return false
	file.store_var(value, false)
	var want := file.get_position()
	file.close()
	return _swap_in(path, want)

static func _swap_in(path: String, want: int) -> bool:
	var tmp := path + ".tmp"
	var got := FileAccess.open(tmp, FileAccess.READ)
	var size := got.get_length() if got != null else -1
	if got != null: got.close()
	if want <= 0 or size != want:
		if FileAccess.file_exists(tmp): DirAccess.remove_absolute(tmp)
		return false
	if FileAccess.file_exists(path):
		if FileAccess.file_exists(path + ".bak"): DirAccess.remove_absolute(path + ".bak")
		DirAccess.rename_absolute(path, path + ".bak")
	return DirAccess.rename_absolute(tmp, path) == OK
## Every file a save writes beside itself (GmSave, market, SaveLock).
const SUFFIXES := ["", ".bak", ".tmp", ".market", ".market.tmp", ".market.bak", ".lock", ".release"]

static func path(slot: int) -> String:
	return folder.path_join("field_contract_v1.json" if slot == 0 else "field_contract_v1_slot%d.json" % (slot + 1))

static func used(slot: int) -> bool:
	for p in [path(slot), path(slot) + ".bak"]:
		if FileAccess.file_exists(p) and not FileAccess.get_file_as_string(p).strip_edges().is_empty(): return true
	return false

static func first_free() -> int:
	for slot in range(COUNT):
		if not used(slot): return slot
	return -1

## What the title shows of a used slot: {lmd, operators, saved (unix time)}.
static func summary(slot: int) -> Dictionary:
	var p := path(slot)
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(p)) if FileAccess.file_exists(p) else null
	if not parsed is Dictionary: return {}
	var lmd := int(parsed.get("gold", 0)) * (1 if int(parsed.get("version", 1)) >= 3 else Economy.LMD_PER_VALUE)
	var roster: Array = parsed.get("base", {}).get("roster", [Operators.AMIYA_GUARD, Operators.LAPPLAND])
	return {"lmd": lmd, "operators": roster.size(), "saved": FileAccess.get_modified_time(p), "finance": str(parsed.get("base", {}).get("play_mode", "")) == "finance"}

## A terminal or ticker of another process writes it now.
static func busy(slot: int) -> bool:
	var lock := SaveLock.new(path(slot), "game")
	var d := lock.current()
	return SaveLock.alive(d) and int(d.get("pid", 0)) != OS.get_process_id()

## Removes the slot's files; false (nothing removed) while another process writes it.
static func delete(slot: int) -> bool:
	if busy(slot): return false
	var p := path(slot)
	for suffix in SUFFIXES:
		if FileAccess.file_exists(p + suffix): DirAccess.remove_absolute(p + suffix)
	var dir := DirAccess.open(p.get_base_dir())
	if dir != null:
		for file in dir.get_files():
			if file.begins_with(p.get_file() + ".reader."): dir.remove(file)
	return true

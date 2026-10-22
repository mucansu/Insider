class_name BuildInfo
extends RefCounted
## Build identity (US-027; S3 addendum `Game.build_id()`). Node-free, no project dependency.
## Identity = game version (`application/config/version`, SemVer, human) + "+" + git short hash, e.g. "0.1.0+a1b2c3d".
## `tools/export.sh` writes `build_info.json` ({"version", "git", "tag", "date", "protocol", "debug"}) into the project root before
## exporting and removes it afterwards, so only exported packages carry it; in the editor / a local run the file is missing and
## the hash part is "dev" ("0.1.0+dev"). Game owns the path (`Game.BUILD_INFO_PATH`; core knows no project paths) and caches the
## label. The protocol number (Game.PROTOCOL_VERSION) is separate and travels in the handshake on its own.

## Hash part when there is no build_info.json (editor, local run, tests).
const DEV := "dev"
const FALLBACK_VERSION := "0.0.0"
## Longest accepted version / hash text (a corrupt file must not flood the menu or the handshake).
const MAX_PART_LENGTH := 32


## Contents of a build_info file; {} if missing or not a JSON object.
static func read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if typeof(parsed) == TYPE_DICTIONARY else {}


## Identity from the file contents and the project version: "<version>+<git>"; missing/invalid parts fall back to the
## project version and "dev".
static func label_from(info: Dictionary, project_version: String) -> String:
	var version: String = _clean(info.get("version", ""))
	if version.is_empty():
		version = _clean(project_version)
	if version.is_empty():
		version = FALLBACK_VERSION
	var git: String = _clean(info.get("git", ""))
	if git.is_empty():
		git = DEV
	return "%s+%s" % [version, git]


## Identity of the build described by the file at `path` (the project version fills a missing version).
static func label_at(path: String) -> String:
	return label_from(read(path), str(ProjectSettings.get_setting("application/config/version", "")))


## A peer-reported identity (handshake) made safe to show: only identity characters, bounded length; "" if not a String.
static func clean_label(value: Variant) -> String:
	return _filter(value, ".-+", MAX_PART_LENGTH * 2 + 1)


## Keeps only [0-9A-Za-z.-] (version and hash characters), cut to MAX_PART_LENGTH.
static func _clean(value: Variant) -> String:
	return _filter(value, ".-", MAX_PART_LENGTH)


static func _filter(value: Variant, extra: String, max_length: int) -> String:
	if typeof(value) != TYPE_STRING:
		return ""
	var out: String = ""
	for c: String in (value as String).strip_edges():
		if (c >= "0" and c <= "9") or (c >= "a" and c <= "z") or (c >= "A" and c <= "Z") or extra.contains(c):
			out += c
	return out.left(max_length)

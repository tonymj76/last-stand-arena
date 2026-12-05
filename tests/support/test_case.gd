extends RefCounted

## Base class for test files. A test fails if it records any failure.

var failures: Array[String] = []


func assert_true(condition: bool, message: String = "expected condition to be true") -> void:
	if not condition:
		failures.append(message)


func assert_false(condition: bool, message: String = "expected condition to be false") -> void:
	assert_true(not condition, message)


func assert_eq(actual, expected, message: String = "") -> void:
	if actual != expected:
		var prefix := message + ": " if message != "" else ""
		failures.append("%sexpected %s but got %s" % [prefix, str(expected), str(actual)])


func assert_has(container, key, message: String = "") -> void:
	if not container.has(key):
		var prefix := message + ": " if message != "" else ""
		failures.append("%smissing key '%s'" % [prefix, str(key)])


func load_json(path: String):
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed == null:
		failures.append("could not read JSON file %s" % path)
		return {}
	return parsed

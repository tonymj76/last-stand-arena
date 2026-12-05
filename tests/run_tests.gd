extends SceneTree

## Minimal test runner (no third-party addons).
##
##   godot --headless --path . -s tests/run_tests.gd                      # unit suite
##   godot --headless --path . -s tests/run_tests.gd -- --suite=known_issues
##   godot --headless --path . -s tests/run_tests.gd -- --suite=all
##
## Every tests/<suite>/test_*.gd file is loaded and each method whose name
## starts with "test_" is run on a fresh instance.
## The exit code is the number of failed tests in the selected suite(s).

const SUITES := ["unit", "known_issues"]


func _init() -> void:
	var selected := "unit"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--suite="):
			selected = arg.trim_prefix("--suite=")

	var total_failed := 0
	for suite in SUITES:
		if selected == "all" or selected == suite:
			total_failed += _run_suite(suite)
	quit(mini(total_failed, 125))


func _run_suite(suite: String) -> int:
	var dir_path := "res://tests/%s" % suite
	var files: Array[String] = []
	for file_name in DirAccess.get_files_at(dir_path):
		if file_name.begins_with("test_") and file_name.ends_with(".gd"):
			files.append(file_name)
	files.sort()

	print("\n=== Suite: %s ===" % suite)
	var passed := 0
	var failed := 0
	for file_name in files:
		var script: GDScript = load("%s/%s" % [dir_path, file_name])
		if script == null:
			print("  ERROR  could not load %s" % file_name)
			failed += 1
			continue
		for method in script.get_script_method_list():
			var method_name: String = method["name"]
			if not method_name.begins_with("test_"):
				continue
			var test_case = script.new()
			test_case.call(method_name)
			var failures: Array = test_case.failures
			if failures.is_empty():
				passed += 1
				print("  PASS   %s :: %s" % [file_name, method_name])
			else:
				failed += 1
				print("  FAIL   %s :: %s" % [file_name, method_name])
				for message in failures:
					print("           - %s" % message)

	print("--- %s: %d passed, %d failed ---" % [suite, passed, failed])
	return failed

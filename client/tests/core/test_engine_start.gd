# What a server asks of the engine: what is taken, when the engine starts again, who agrees.
extends SceneTree

const Checks := preload("res://tests/support/checks.gd")
const JsonFile := preload("res://src/core/json_file.gd")
const EngineStart := preload("res://src/core/engine_start.gd")
const CONTRACT := "res://../protocol/messages.json"
const TEMPLATE := "res://../server/config/server.example.json"
const PAGE := "res://../web/shell/engine_start.js"
const PAGE_ROW := "(\\w+): \\['([a-z0-9_/]+)', (\\d+), (\\d+)\\]"
const OWN := {"lights_per_object": 8, "renderable_lights": 32}
const MORE := {"lights_per_object": 32, "renderable_lights": 64}
# As the page is given them: whole numbers, written as JSON.
const OWN_TEXT := '{"lights_per_object":8,"renderable_lights":32}'
const MORE_TEXT := '{"lights_per_object":32,"renderable_lights":64}'
const TO_ASKING := '{"path":"/asking","title":"Asking"}'
const TO_PLAIN := '{"path":"","title":"Plain"}'
const PLAIN := {"title": "Plain", "path": ""}
const ASKING := {"title": "Asking", "path": "/asking", "engine": MORE}
const ALSO_ASKING := {"title": "Also asking", "path": "/also", "engine": MORE}
const FEWEST_CHECKS := 58

var _check := Checks.new()


# Stands in for the page: what it was loaded again for, and what the game asks it to keep.
class FakePage:
	extends RefCounted

	var loaded_for: Variant
	var keeps := true
	var restarts := []

	func heading() -> Variant:
		var note: Variant = loaded_for
		loaded_for = null
		return note

	func restart(asked: String, note: String) -> bool:
		if keeps:
			restarts.append([asked, note])
		return keeps


func _initialize() -> void:
	_takes_only_what_is_allowed()
	_starts_again_only_when_needed()
	_goes_on_where_nothing_can_start_again()
	_never_starts_twice_for_one_server()
	_agrees_with_the_contract()
	_agrees_with_the_page()
	_check.finish(self, "test_engine_start.gd", FEWEST_CHECKS)


func _asked(engine: Variant) -> Dictionary:
	return EngineStart.wanted({"engine": engine})


func _takes_only_what_is_allowed() -> void:
	_check.same(EngineStart.wanted({}), OWN, "a server that says nothing gets the engine's own")
	_check.same(EngineStart.running(), OWN, "which is what the project starts the engine with")
	_check.same(_asked(MORE), MORE, "whole numbers in range are taken")
	_check.same(_asked({"lights_per_object": 32.0, "renderable_lights": 64.0}), MORE,
			"as JSON gives them")
	_check.same(_asked({"lights_per_object": 64, "renderable_lights": 128}),
			{"lights_per_object": 64, "renderable_lights": 128}, "up to the most")
	_check.same(_asked({"renderable_lights": 64}),
			{"lights_per_object": 8, "renderable_lights": 64}, "one may be asked alone")
	var unfit := [7, 65, 1000000, -32, 32.5, NAN, INF, "32", true, null, [32], {"value": 32}]
	for value: Variant in unfit:
		_check.same(_asked({"lights_per_object": value, "renderable_lights": 64}),
				{"lights_per_object": 8, "renderable_lights": 64},
				"%s is passed over and the rest is taken" % [value])
	_check.same(_asked({"renderable_lights": 31}), OWN, "less than the engine's own is not taken")
	_check.same(_asked({"renderable_lights": 129}), OWN, "nor more than the most")
	var wider := MORE.merged({"physics_ticks": 120, "rendering/renderer/rendering_method": "x"})
	_check.same(_asked(wider), MORE, "other names are ignored")
	for entry: Variant in [null, 32, "32/64", [32, 64]]:
		_check.same(_asked(entry), OWN, "an entry like %s asks for nothing" % [entry])


func _starts_again_only_when_needed() -> void:
	var page := FakePage.new()
	var engine := EngineStart.new(page)
	_check.same(engine.take_heading(), {}, "a first start was made for no server")
	_check.ok(not engine.restarts_for(PLAIN), "a server the engine already suits is gone to")
	_check.same(page.restarts, [], "without asking the page for anything")
	_check.ok(engine.restarts_for(ASKING), "a server that asks for more starts the engine again")
	_check.same(page.restarts, [[MORE_TEXT, TO_ASKING]], "with what it asks, to go to it")
	engine.started_with = MORE.duplicate()
	_check.ok(not engine.restarts_for(ASKING), "an engine started with that goes there")
	_check.ok(engine.restarts_for(PLAIN), "and is started again for a server that asks nothing")
	_check.same(page.restarts[-1], [OWN_TEXT, TO_PLAIN], "with the engine's own values")


func _goes_on_where_nothing_can_start_again() -> void:
	var native := EngineStart.new(null)
	_check.ok(not native.restarts_for(ASKING), "with no page the server is gone to as it is")
	_check.same(native.take_heading(), {}, "and there was no server to go to")
	var page := FakePage.new()
	page.keeps = false
	var forgetful := EngineStart.new(page)
	_check.ok(not forgetful.restarts_for(ASKING), "so is it when the page can keep nothing")


func _never_starts_twice_for_one_server() -> void:
	var page := FakePage.new()
	page.loaded_for = TO_ASKING
	var engine := EngineStart.new(page)
	_check.same(engine.take_heading(), {"path": "/asking", "title": "Asking"},
			"the start says which server it was for")
	_check.same(engine.take_heading(), {}, "once")
	_check.ok(not engine.restarts_for(ASKING), "an engine started for a server goes there")
	_check.same(page.restarts, [], "even when it did not get what the server asks")
	_check.ok(engine.restarts_for(ALSO_ASKING), "another server may still start it again")
	page.loaded_for = TO_PLAIN
	_check.same(EngineStart.new(page).take_heading(), {"path": "", "title": "Plain"},
			"the main server's path is empty")
	for note: Variant in ["", "/asking", "[1]", '{"path":7,"title":"x"}', '{"path":"/x"}', 7]:
		page.loaded_for = note
		_check.same(EngineStart.new(page).take_heading(), {}, "%s names no server" % [note])


func _agrees_with_the_contract() -> void:
	var contract := JsonFile.read(CONTRACT)
	var ranges: Dictionary = contract["types"]["engine"]["object"]
	var names: Dictionary = contract["engine"]["settings"]
	var template: Dictionary = JsonFile.read(TEMPLATE)["engine"]
	_check.same(EngineStart.SETTINGS.keys(), ranges.keys(), "the contract's names")
	_check.same(names.keys(), ranges.keys(), "each with its setting")
	_check.same(template.keys(), ranges.keys(), "and each in the settings template")
	for name: String in EngineStart.SETTINGS:
		var row: Array = EngineStart.SETTINGS[name]
		_check.same(row[EngineStart.SETTING], names[name], "%s: the setting" % name)
		_check.same([float(row[EngineStart.OWN]), float(row[EngineStart.MOST])],
				ranges[name]["int"], "%s: the range" % name)
		_check.same(float(row[EngineStart.OWN]), template[name], "%s: the template" % name)
		_check.ok(ProjectSettings.has_setting(row[EngineStart.SETTING]),
				"%s: the engine has the setting" % name)


func _agrees_with_the_page() -> void:
	var rows := {}
	var pattern := RegEx.create_from_string(PAGE_ROW)
	for found in pattern.search_all(FileAccess.get_file_as_string(PAGE)):
		rows[found.get_string(1)] = [found.get_string(2), int(found.get_string(3)),
				int(found.get_string(4))]
	_check.same(rows, EngineStart.SETTINGS, "the page takes the same settings")

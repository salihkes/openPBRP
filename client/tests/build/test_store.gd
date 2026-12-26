# Tests the store: changes with pages read late, gaps, hostile data, previews and sounds.
extends SceneTree

const Check := preload("res://tests/support/checks.gd")
const Close := preload("res://tests/build/close.gd")
const Wire := preload("res://tests/build/wire.gd")
const Store := preload("res://plugins/build/store.gd")
const Parts := preload("res://plugins/build/parts.gd")
const Cues := preload("res://plugins/build/cues.gd")
const FakeSounds := preload("res://tests/build/fake_sounds.gd")
const R := Wire.RADIUS

var check := Check.new()
var changed := []
var resets := 0
var out_of_step := 0
var now_msec := 0


func _initialize() -> void:
	_test_changes_in_step()
	_test_gaps_and_duplicates()
	_test_pages_read_late()
	_test_pages_wait_for_changes_on_their_way()
	_test_a_missing_change_fails_the_reading()
	_test_hostile_data()
	_test_previews()
	_test_changes_are_announced_once_each()
	_test_reading_announces_nothing()
	_test_sounds_of_changes()
	_test_runs_of_changes_sound_once()
	_test_no_sound_module()
	check.finish(self, "test_store", 121)


func _fresh() -> Store:
	var store := Store.new()
	changed = []
	resets = 0
	out_of_step = 0
	store.changed.connect(func(id): changed.append(id))
	store.reset.connect(func(): resets += 1)
	store.out_of_step.connect(func(): out_of_step += 1)
	return store


# A store that has read one page holding parts 1 and 2 at revision 10.
func _read() -> Store:
	var store := _fresh()
	store.begin_reading()
	store.add_page(10, [Wire.part(1), Wire.part(2)])
	check.ok(store.finish_reading(), "one page with nothing kept finishes")
	return store


func _test_changes_in_step() -> void:
	var store := _read()
	check.same(store.revision, 10, "revision after reading")
	check.same(resets, 1, "reading announces a reset")
	store.receive("created", {"rev": 11, "parts": [Wire.part(3, {"shape": "wedge"})]})
	store.receive("transformed", {"rev": 12, "items": [Wire.placement(1, 9.0)]})
	store.receive("styled", {"rev": 13, "items": [Wire.finish(2, [255, 0, 0])]})
	store.receive("lit", {"rev": 14, "items": [Wire.lamp(3, "spot")]})
	store.receive("deleted", {"rev": 15, "ids": [2]})
	check.same(store.revision, 15, "revision follows the changes")
	check.same(changed, [3, 1, 2, 3, 2], "each change names the parts it touched")
	check.same(store.part(3)["shape"], "wedge", "created part")
	_near(store.part(1)["at"], Vector3(0, 0, R + 9.0), "transformed part moved")
	_near(store.part(1)["size"], Vector3.ONE, "transformed part resized")
	check.same(store.part(1)["material"], "plastic", "a transform leaves the finish")
	check.same(store.part(3)["light"]["kind"], "spot", "lit part")
	check.ok(store.part(2).is_empty(), "deleted part is gone")
	check.same(store.count(), 2, "count")
	check.same(store.owned_by("Maker"), 2, "owned")
	check.same(store.owned_by("maker"), 0, "names are exact")
	store.receive("wiped", {"rev": 16})
	check.same(store.count(), 0, "wiped")
	check.same(store.ids(), [], "no ids after a wipe")


func _test_gaps_and_duplicates() -> void:
	var store := _read()
	store.receive("transformed", {"rev": 10, "items": [Wire.placement(1, 50.0)]})
	store.receive("transformed", {"rev": 4, "items": [Wire.placement(1, 60.0)]})
	_near(store.part(1)["at"], Vector3(0, 0, R + 2.0), "old changes are ignored")
	check.same(out_of_step, 0, "an old change is no gap")
	store.receive("transformed", {"rev": 11, "items": [Wire.placement(1, 3.0)]})
	store.receive("transformed", {"rev": 11, "items": [Wire.placement(1, 70.0)]})
	_near(store.part(1)["at"], Vector3(0, 0, R + 3.0), "a change is applied once")
	store.receive("transformed", {"rev": 13, "items": [Wire.placement(1, 80.0)]})
	check.same(out_of_step, 1, "a skipped revision is reported")
	_near(store.part(1)["at"], Vector3(0, 0, R + 3.0), "and the change after it is held back")
	check.same(store.revision, 11, "the revision stays at the last in step")


# Three pages read at revisions 10, 12 and 13 while changes 11 to 15 arrive.
func _test_pages_read_late() -> void:
	var store := _fresh()
	store.begin_reading()
	store.receive("transformed", {"rev": 9, "items": [Wire.placement(1, 99.0)]})
	store.add_page(10, [Wire.part(1), Wire.part(2)])
	store.receive("transformed", {"rev": 11, "items": [Wire.placement(1, 5.0)]})
	store.receive("deleted", {"rev": 12, "ids": [4]})
	store.add_page(12, [Wire.part(3)])
	store.receive("created", {"rev": 13, "parts": [Wire.part(6)]})
	store.add_page(13, [Wire.part(5), Wire.part(6)])
	store.receive("styled", {"rev": 14, "items": [Wire.finish(5, [1, 2, 3])]})
	store.receive("styled", {"rev": 14, "items": [Wire.finish(5, [9, 9, 9])]})
	store.receive("transformed", {"rev": 15, "items": [Wire.placement(3, 7.0)]})
	check.same(changed, [], "nothing is shown while reading")
	check.ok(store.finish_reading(), "reading finishes")
	check.same(store.revision, 15, "the revision is the newest change applied")
	var ids := store.ids()
	ids.sort()
	check.same(ids, [1, 2, 3, 5, 6], "every part once, the deleted one gone")
	_near(store.part(1)["at"], Vector3(0, 0, R + 5.0), "a change newer than its page applies")
	_near(store.part(3)["at"], Vector3(0, 0, R + 7.0), "a change after the last page applies")
	check.same(store.part(5)["color"], Color8(1, 2, 3), "a duplicate of a kept change is dropped")
	check.same(store.part(2)["material"], "plastic", "the change older than every page is dropped")
	store.receive("deleted", {"rev": 16, "ids": [1]})
	check.same(store.revision, 16, "and the stream carries on in step")
	check.same(out_of_step, 0, "with no gap")


func _test_pages_wait_for_changes_on_their_way() -> void:
	var store := _fresh()
	store.begin_reading()
	store.add_page(10, [Wire.part(1)])
	store.add_page(12, [Wire.part(2)])
	check.ok(not store.finish_reading(), "pages two revisions apart need the changes between")
	store.receive("transformed", {"rev": 11, "items": [Wire.placement(1, 4.0)]})
	check.ok(not store.finish_reading(), "one of two is not enough")
	store.receive("transformed", {"rev": 12, "items": [Wire.placement(1, 6.0)]})
	check.ok(store.finish_reading(), "once both have arrived the reading finishes")
	_near(store.part(1)["at"], Vector3(0, 0, R + 6.0), "and they are applied in order")
	check.same(store.revision, 12, "up to the newest page")


func _test_a_missing_change_fails_the_reading() -> void:
	var store := _fresh()
	store.begin_reading()
	store.add_page(10, [Wire.part(1)])
	store.receive("transformed", {"rev": 12, "items": [Wire.placement(1, 4.0)]})
	check.ok(not store.finish_reading(), "a kept change with one missing before it fails")
	check.same(store.revision, Store.NOT_READ, "nothing is adopted")
	store.begin_reading()
	store.add_page(12, [Wire.part(1, {"p": [0.0, 0.0, R + 4.0]})])
	check.ok(store.finish_reading(), "reading again succeeds")
	_near(store.part(1)["at"], Vector3(0, 0, R + 4.0), "with the page's own state")


func _test_hostile_data() -> void:
	var bad_parts := [
		null, 5, "part", [], {}, Wire.part(0), Wire.part(-3), Wire.part(1, {"id": 1.5}),
		Wire.part(1, {"shape": "torus"}), Wire.part(1, {"owner": 7}),
		Wire.part(1, {"p": [0.0, 0.0]}), Wire.part(1, {"p": [0.0, "x", 0.0]}),
		Wire.part(1, {"p": [0.0, 0.0, 5000.0]}), Wire.part(1, {"q": [0.0, 0.0, 0.0, 0.0]}),
		Wire.part(1, {"q": [2.0, 0.0, 0.0, 0.0]}), Wire.part(1, {"size": [0.0, 1.0, 1.0]}),
		Wire.part(1, {"size": [1.0, 1.0, 900.0]}), Wire.part(1, {"color": [1, 2]}),
		Wire.part(1, {"color": [1, 2, 300]}), Wire.part(1, {"color": [0.5, 0.5, 0.5]}),
		Wire.part(1, {"material": "wood"}), Wire.part(1, {"transparency": 1.5}),
		Wire.part(1, {"reflectance": "shiny"}), Wire.part(1, {"collide": 1}),
		Wire.part(1, {"group": -1}), Wire.part(1, {"group": 0.5}), Wire.part(1, {"light": null}),
		Wire.part(1, {"light": Wire.lamp(1, "laser")["light"]}),
	]
	for bad: Variant in bad_parts:
		check.ok(Parts.from_wire(bad).is_empty(), "refuses part %s" % [bad])
	var store := _read()
	var before := store.part(1)
	var stamp := 10
	var junk := [
		["created", {"parts": bad_parts}], ["created", {"parts": "many"}], ["created", {}],
		["transformed", {"items": [null, 5, {"id": 1}, Wire.placement(77, 1.0)]}],
		["transformed", {"items": [{"id": 1, "p": [0, 0, R], "q": [0, 0, 0, 1],
				"size": [-1, 1, 1]}]}],
		["styled", {"items": [Wire.finish(1, [300, 0, 0]), {"id": "1"}]}],
		["lit", {"items": [Wire.lamp(1, "laser"), {"id": 1, "light": 5}]}],
		["deleted", {"ids": [null, "1", -4, 1.5, 999]}], ["deleted", {"ids": 1}],
		["unknown", {"ids": [1]}],
	]
	for entry: Array in junk:
		stamp += 1
		var data: Dictionary = entry[1]
		data["rev"] = stamp
		store.receive(entry[0], data)
	check.same(store.revision, stamp, "junk still moves the revision on")
	check.same(store.count(), 2, "and adds or removes nothing")
	check.same(store.part(1), before, "and alters nothing")
	for rev: Variant in [null, "12", -1, 1.5, NAN]:
		store.receive("wiped", {"rev": rev})
	store.receive("wiped", {})
	check.same(store.count(), 2, "a change without a sound revision is ignored")
	check.same(out_of_step, 0, "and is no gap")


func _test_previews() -> void:
	var store := _read()
	var confirmed := store.part(1)
	var draft := Parts.copy(confirmed)
	draft["at"] = Vector3(1, 2, 3)
	store.show(1, draft)
	check.same(store.part(1), confirmed, "showing without a hold does nothing")
	store.hold(1, draft)
	check.same(store.part(1)["at"], Vector3(1, 2, 3), "a held part shows its preview")
	check.same(store.confirmed(1), confirmed, "what the server confirmed is kept")
	store.receive("transformed", {"rev": 11, "items": [Wire.placement(1, 8.0)]})
	check.same(store.part(1)["at"], Vector3(1, 2, 3),
			"the preview outlasts changes from the server")
	store.hold(1, draft)
	store.release(1)
	check.ok(store.is_held(1), "two holds need two releases")
	store.release(1)
	_near(store.part(1)["at"], Vector3(0, 0, R + 8.0), "released, it shows the confirmed part")
	store.hold(2, {})
	check.ok(store.part(2).is_empty(), "an empty preview hides a part")
	check.ok(2 in store.ids(), "a hidden part is still listed")
	store.release(2)
	check.ok(not store.part(2).is_empty(), "and shows again once released")
	draft["id"] = -5
	store.hold(-5, draft)
	check.ok(-5 in store.ids(), "a part the server has not heard of is listed while held")
	check.same(store.count(), 2, "but is not counted")
	store.release(-5)
	check.ok(not -5 in store.ids() and store.part(-5).is_empty(), "and goes when released")
	store.release(-5)
	check.same(changed.count(-5), 2, "it was announced when shown and when it went")


func _test_changes_are_announced_once_each() -> void:
	var store := _read()
	var made := []
	var unmade := []
	store.made.connect(func(at): made.append(at))
	store.unmade.connect(func(at): unmade.append(at))
	var three := [Wire.part(3, {"p": [5.0, 0.0, R]}), Wire.part(4), Wire.part(5)]
	store.receive("created", {"rev": 11, "parts": three})
	check.same(made, [Vector3(5, 0, R)],
			"three parts made at once are announced once, at the first")
	store.receive("transformed", {"rev": 12, "items": [Wire.placement(3, 9.0)]})
	store.receive("styled", {"rev": 13, "items": [Wire.finish(3, [1, 2, 3])]})
	store.receive("lit", {"rev": 14, "items": [Wire.lamp(3, "point")]})
	check.ok(made.size() == 1 and unmade.is_empty(), "altering parts announces nothing")
	store.receive("deleted", {"rev": 15, "ids": [99, 3, 4]})
	check.same(unmade, [Vector3(0, 0, R + 9.0)],
			"a deletion is announced once, where its first part stood")
	store.receive("deleted", {"rev": 16, "ids": [99, 98]})
	check.same(unmade.size(), 1, "deleting parts that do not exist announces nothing")
	store.receive("created", {"rev": 17, "parts": [null, Wire.part(0), {"id": 7}]})
	check.same(made.size(), 1, "a creation holding no sound part announces nothing")
	store.receive("created", {"rev": 17, "parts": [Wire.part(8)]})
	check.same(made.size(), 1, "a change that is out of step announces nothing")
	store.receive("wiped", {"rev": 18})
	check.same(unmade, [Vector3(0, 0, R + 9.0), null], "a wipe is announced once, at no place")
	store.receive("wiped", {"rev": 19})
	check.same(unmade.size(), 2, "wiping an empty world announces nothing")


func _test_reading_announces_nothing() -> void:
	var store := _fresh()
	var heard := []
	store.made.connect(func(at): heard.append(at))
	store.unmade.connect(func(at): heard.append(at))
	store.begin_reading()
	store.add_page(10, [Wire.part(1), Wire.part(2)])
	store.receive("created", {"rev": 11, "parts": [Wire.part(3)]})
	store.receive("deleted", {"rev": 12, "ids": [1]})
	check.ok(store.finish_reading(), "reading with kept changes finishes")
	check.same(store.count(), 2, "the kept changes were applied")
	check.same(heard, [], "parts read from the pages and changes kept meanwhile are not announced")
	store.receive("created", {"rev": 13, "parts": [Wire.part(4)]})
	check.same(heard.size(), 1, "the first change after reading is")


func _cues(store: Store, sounds: Node) -> Cues:
	now_msec = 0
	return Cues.new(sounds, store, func(): return now_msec)


func _test_sounds_of_changes() -> void:
	var store := _read()
	var sounds := FakeSounds.new()
	var cues := _cues(store, sounds)
	check.same(sounds.played, [], "parts that were there already make no sound")
	store.receive("created", {"rev": 11, "parts": [Wire.part(3), Wire.part(4)]})
	check.same(sounds.played, [[Cues.PLACE, Vector3(0, 0, R + 2.0)]],
			"making parts plays the place sound once, where they stand")
	now_msec += 1000
	store.receive("transformed", {"rev": 12, "items": [Wire.placement(3, 9.0)]})
	check.same(sounds.played.size(), 1, "moving a part makes no sound")
	store.receive("deleted", {"rev": 13, "ids": [3, 4]})
	check.same(sounds.played[-1], [Cues.DELETE, Vector3(0, 0, R + 9.0)],
			"deleting parts plays the delete sound once, where they stood")
	now_msec += 1000
	store.receive("wiped", {"rev": 14})
	check.same(sounds.played[-1], [Cues.DELETE, null],
			"a wipe plays the delete sound once, at no place")
	check.same(sounds.played.size(), 3, "three sounds in all")
	cues.play(Cues.SELECT)
	cues.play(Cues.TOOL)
	check.same(sounds.played.slice(3), [[Cues.SELECT, null], [Cues.TOOL, null]],
			"the builder's own selecting and tool sounds are flat")
	sounds.free()


# A clone of dozens arrives as many changes a moment apart; so does a moderator's clearing.
func _test_runs_of_changes_sound_once() -> void:
	var store := _read()
	var sounds := FakeSounds.new()
	var cues := _cues(store, sounds)
	var stamp := 10
	for i in 40:
		stamp += 1
		now_msec += 50
		store.receive("created", {"rev": stamp, "parts": [Wire.part(100 + i)]})
	check.same(sounds.count(Cues.PLACE), 1,
			"forty creations a twentieth of a second apart sound once")
	now_msec += Cues.RUN_MSEC - 1
	stamp += 1
	store.receive("created", {"rev": stamp, "parts": [Wire.part(200)]})
	check.same(sounds.count(Cues.PLACE), 1, "one more just inside the run is still the same run")
	stamp += 1
	store.receive("deleted", {"rev": stamp, "ids": [200]})
	check.same(sounds.count(Cues.DELETE), 1, "a deletion during a run of creations is heard")
	now_msec += Cues.RUN_MSEC
	stamp += 1
	store.receive("created", {"rev": stamp, "parts": [Wire.part(201)]})
	check.same(sounds.count(Cues.PLACE), 2, "a creation after a pause sounds again")
	for i in 40:
		stamp += 1
		now_msec += 50
		store.receive("deleted", {"rev": stamp, "ids": [100 + i]})
	check.same(sounds.count(Cues.DELETE), 2,
			"forty deletions in a run sound once more, not forty times")
	check.ok(cues != null, "the cues were alive throughout")
	sounds.free()


func _test_no_sound_module() -> void:
	var store := _read()
	var cues := _cues(store, null)
	store.receive("created", {"rev": 11, "parts": [Wire.part(3)]})
	store.receive("deleted", {"rev": 12, "ids": [3]})
	cues.play(Cues.SELECT)
	check.same(store.count(), 2, "without a sound module changes go on silently")
	var sounds := FakeSounds.new()
	cues.sounds = sounds
	sounds.free()
	cues.play(Cues.TOOL)
	store.receive("wiped", {"rev": 13})
	check.same(store.count(), 0, "a sound module that has gone is left alone")


func _near(got: Variant, wanted: Variant, what: String, slack := Close.SLACK) -> void:
	Close.near(check, got, wanted, what, slack)

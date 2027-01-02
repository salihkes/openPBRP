# The list of servers: its rows, the bars, choosing, and typed addresses of other sites.
extends "res://tests/ui/ui_test.gd"

const PopulationBars := preload("res://src/ui/population_bars.gd")
const AddressWindow := preload("res://src/ui/address_window.gd")
const LIST := "res://src/ui/server_list.gd"
const ADDRESSES := {
	"play.example.com": "https://play.example.com",
	" Play.Example.com/game/ ": "https://play.example.com/game/",
	"http://localhost:2053": "http://localhost:2053",
	"127.0.0.1:2053": "https://127.0.0.1:2053",
	"": "", "example": "", "ftp://example.com": "", "ht!tp:// bad": "",
	"javascript:alert(1)": "", "https://example.com/?a=<b>": "", "me@example.com": "",
}

var _screen: Control
var _chosen := []


func run() -> void:
	fewest_checks = 44
	await _shows_every_server()
	await _follows_the_list()
	await _chooses_the_only_server()
	await _chooses_the_awaited_server()
	await _shows_a_server_being_opened()
	await _tries_again()
	_counts_bars()
	_reads_addresses()


func _start() -> void:
	_chosen.clear()
	_screen = open(LIST)
	_screen.chosen.connect(_chosen.append)
	await settle(5)


func _rows() -> Array:
	return part(_screen, "Rows").get_children()


func _shows_every_server() -> void:
	await _start()
	var titles := _rows().map(func(row): return part(row, "Title").text)
	checks.same(titles, Fixtures.SERVERS.map(func(server): return server["title"]),
			"a row for each server")
	checks.same(_chosen, [], "with several servers the player chooses")
	checks.ok("3 of 100 players online" in _rows()[0].tooltip_text, "a row tells the numbers")
	_rows()[1].pressed.emit()
	checks.same(_chosen, [Fixtures.SERVERS[1]], "pressing a row chooses that server")


func _follows_the_list() -> void:
	net.replies["/api/servers"] = Fixtures.servers_reply(Fixtures.SERVERS.slice(1))
	_screen.arrive()
	await settle(5)
	checks.same(_rows().size(), 2, "a server that is gone leaves the list")
	checks.same(part(_rows()[0], "Title").text, "Second", "and the rows show those that remain")
	await close(_screen)


func _chooses_the_only_server() -> void:
	net.replies["/api/servers"] = Fixtures.servers_reply(Fixtures.SERVERS.slice(0, 1))
	await _start()
	checks.same(_chosen, [Fixtures.SERVERS[0]], "the only server is chosen at once")
	await close(_screen)


# As after the engine was started again for a server the player had already chosen.
func _start_awaiting(path: String) -> void:
	_chosen.clear()
	var layer := CanvasLayer.new()
	root.add_child(layer)
	_screen = load(LIST).new()
	_screen.awaited = {"path": path, "title": "Awaited"}
	_screen.chosen.connect(_chosen.append)
	layer.add_child(_screen)
	checks.same(part(_screen, "Status").text, "Opening Awaited…", "a server awaited is named")
	checks.ok(not part(_screen, "Rows").visible, "in place of the list")
	await settle(5)


func _chooses_the_awaited_server() -> void:
	net.replies["/api/servers"] = Fixtures.servers_reply(Fixtures.SERVERS)
	await _start_awaiting("/second")
	checks.same(_chosen, [Fixtures.SERVERS[1]], "the server awaited is chosen at once")
	await close(_screen)
	await _start_awaiting("")
	checks.same(_chosen, [Fixtures.SERVERS[0]], "so is the main one, whose path is empty")
	await close(_screen)
	await _start_awaiting("/gone")
	checks.same(_chosen, [], "a server that is no longer listed is not chosen")
	checks.ok(part(_screen, "Rows").visible, "and the player chooses from the list")
	checks.same(_rows().size(), 3, "which shows every server")
	_screen.arrive()
	await settle(5)
	checks.same(_chosen, [], "asking again chooses nothing either")
	await close(_screen)


func _shows_a_server_being_opened() -> void:
	await _start()
	_screen.open(Fixtures.SERVERS[1])
	checks.ok(not part(_screen, "Rows").visible, "a server being opened takes the list away")
	checks.same(part(_screen, "Status").text, "Opening Second…", "and is named")
	checks.ok(part(_screen, "Status").visible, "where the player sees it")
	await close(_screen)


func _tries_again() -> void:
	net.replies.erase("/api/servers")
	await _start()
	checks.ok(part(_screen, "Status").visible, "it says the list cannot be had")
	checks.ok(part(_screen, "Retry").visible, "and offers to try again")
	net.replies["/api/servers"] = Fixtures.servers_reply(Fixtures.SERVERS)
	press(_screen, "Retry")
	await settle(5)
	checks.same(_rows().size(), 3, "trying again shows the list")
	checks.ok(not part(_screen, "Status").visible, "and clears the message")
	await close(_screen)


func _counts_bars() -> void:
	for expected: Array in [[0, 0], [1, 1], [20, 1], [21, 2], [80, 4], [99, 4], [100, 5], [120, 5]]:
		checks.same(PopulationBars.lit(expected[0], 100), expected[1],
				"%d of 100 players light %d bars" % expected)


func _reads_addresses() -> void:
	for typed: String in ADDRESSES:
		checks.same(AddressWindow.page_of(typed), ADDRESSES[typed], "the address '%s'" % typed)

# The download card: quiet for content already on the device, shown for a real download.
extends "res://tests/ui/ui_test.gd"

const MEGABYTE := 1048576
const LONGER_THAN_PROMPT := 0.6

var _card: Control


func run() -> void:
	fewest_checks = 5
	_card = open("res://src/ui/download_card.gd")
	await settle()
	await _stays_hidden_for_what_arrives_at_once()
	await _shows_what_takes_time()
	await close(_card)


func _stays_hidden_for_what_arrives_at_once() -> void:
	packs.download_progress.emit("town", 0, 4 * MEGABYTE)
	await settle()
	packs.download_progress.emit("town", 4 * MEGABYTE, 4 * MEGABYTE)
	packs.download_finished.emit("town")
	checks.ok(not _card.visible, "content that arrives at once is not announced")


func _shows_what_takes_time() -> void:
	packs.download_progress.emit("city_hall", 0, 4 * MEGABYTE)
	checks.ok(not _card.visible, "a download is not announced the moment it starts")
	await create_timer(LONGER_THAN_PROMPT).timeout
	packs.download_progress.emit("city_hall", MEGABYTE, 4 * MEGABYTE)
	checks.ok(_card.visible, "a download that takes time is announced")
	var detail: Label = part(_card, "Detail")
	checks.ok(detail.text.begins_with("City Hall\n25%"), "with its name and how far it is")
	packs.download_finished.emit("city_hall")
	checks.ok(not _card.visible, "and the card goes once it is here")

# The short hash this client was built with, or "" when run from the editor without a build.
extends RefCounted

const JsonFile := preload("res://src/core/json_file.gd")
const PATH := "res://data/build.json"
const QUERY := "?v=%s"


static func id() -> String:
	return str(JsonFile.read(PATH).get("build", ""))


# What a built client adds to the socket address so the server can tell a stale page.
static func query() -> String:
	return "" if id() == "" else QUERY % id()

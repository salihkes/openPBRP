# Changes to a look for the interface to send, and the names it shows for what the catalog offers.
extends RefCounted

const Catalog := preload("res://src/character/catalog.gd")


# The look as the game wears it; anything that is not a look becomes the default one.
static func clean(look: Variant) -> Dictionary:
	return Catalog.clean_look(look if look is Dictionary else {})


static func changed(look: Dictionary, key: String, value: Variant) -> Dictionary:
	var copy := look.duplicate(true)
	copy[key] = value
	return copy


# The look after choosing an item: off if worn, otherwise on in place of its slot's item.
static func with_item_toggled(look: Dictionary, item: String) -> Dictionary:
	var worn: Array = look["items"].duplicate()
	if worn.has(item):
		worn.erase(item)
		return changed(look, "items", worn)
	var slot: Variant = Catalog.item(item).get("slot")
	if slot != null:
		worn = worn.filter(func(other): return Catalog.item(other).get("slot") != slot)
	worn.append(item)
	return changed(look, "items", worn)


# The name shown for one of the catalog's entries: its label, or its key in plain words.
static func label(entries: Dictionary, key: String) -> String:
	var entry: Variant = entries.get(key)
	var stated: Variant = entry.get("label") if entry is Dictionary else null
	return stated if stated is String else key.capitalize()

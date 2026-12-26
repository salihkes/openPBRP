# A stand-in for the galactic map: a control that opens, closes and says so.
extends Control

signal closed


func is_open() -> bool:
	return visible

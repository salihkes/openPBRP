# Checks that numbers or vectors are close, counted through the shared test counter.
extends RefCounted

const SLACK := 1.0e-4


static func near(check: RefCounted, got: Variant, wanted: Variant, what: String,
		slack := SLACK) -> void:
	if got is Vector3:
		check.ok((got - wanted).length() <= slack, "%s: got %s, wanted %s" % [what, got, wanted])
	else:
		check.near(got, wanted, what, slack)

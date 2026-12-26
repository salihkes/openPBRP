# Counts a test's checks and failures and ends the run with the matching exit code.
extends RefCounted

const CLOSE := 1.0e-5

var checks := 0
var failures := 0


func ok(passed: bool, what: String) -> void:
	checks += 1
	if not passed:
		failures += 1
		print("FAILED: ", what)


func same(got: Variant, wanted: Variant, what: String) -> void:
	ok(got == wanted, "%s: got %s, wanted %s" % [what, got, wanted])


func near(got: float, wanted: float, what: String, slack := CLOSE) -> void:
	ok(absf(got - wanted) <= slack, "%s: got %s, wanted %s within %s" % [what, got, wanted, slack])


# Ends a run this copy of the project cannot make, without failing it.
func skip(tree: SceneTree, title: String, missing: String) -> void:
	print("%s: skipped, %s is not here" % [title, missing])
	tree.quit(0)


# Prints the result and quits. A run with fewer checks than at_least fails, so a test that
# stopped early cannot pass by silence.
func finish(tree: SceneTree, title: String, at_least := 1) -> void:
	if checks < at_least:
		failures += 1
		print("FAILED: only %d of at least %d checks ran" % [checks, at_least])
	print("%s: %d checks, %d failed" % [title, checks, failures])
	tree.quit(1 if failures > 0 else 0)

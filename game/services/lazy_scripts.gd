extends RefCounted
## Screens and pages that open only on a tap are loaded then, by path, not
## preloaded with the flow that shows them: a preload loads at boot, before
## Home, with every script the screen brings (claude startup trace). A flow
## keeps the path as a const, makes the screen with load(PATH).new() and asks
## is_a() where it used `is`.

## Whether value is a live object whose script is the one at path, or extends
## it (what `value is Script` says), without loading that script.
static func is_a(value: Variant, path: String) -> bool:
	if not is_instance_valid(value) or not value is Object: return false
	var script: Variant = (value as Object).get_script()
	while script is Script:
		if (script as Script).resource_path == path: return true
		script = (script as Script).get_base_script()
	return false

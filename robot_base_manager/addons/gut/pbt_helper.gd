# addons/gut/pbt_helper.gd
class_name PBTHelper
extends RefCounted

static func run_property(test: GutTest, iterations: int, generator: Callable, property: Callable) -> void:
	for i in range(iterations):
		var input = generator.call()
		var result = property.call(input)
		test.assert_true(result, "Property failed on iteration %d with input: %s" % [i, str(input)])

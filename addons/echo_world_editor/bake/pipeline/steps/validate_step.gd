class_name ValidateStep
extends BakeStep

var _validators: Array[BakeValidator]


func get_id() -> StringName:
	return &"validate"


func get_display_name() -> String:
	return "ValidateStep"


func _init(validators: Array[BakeValidator] = []) -> void:
	# Default validator list is addressed in S3/S5. Until the addon owns its
	# own validators, the default is empty so callers must inject them.
	_validators = validators


func get_validators() -> Array[BakeValidator]:
	return _validators


func run(context: RoomBakeContext) -> RoomBakeContext:
	for validator in _validators:
		validator.validate(context)
	return context

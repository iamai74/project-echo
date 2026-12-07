class_name ValidateStep
extends BakeStep

var _validators: Array[BakeValidator]


func get_id() -> StringName:
	return &"validate"


func get_display_name() -> String:
	return "ValidateStep"


func _init(validators: Array[BakeValidator] = []) -> void:
	_validators = create_default_validators() if validators.is_empty() else validators


## Build the default validator set.
##
## Returns the seven built-in validators followed by every validator registered
## in `ValidatorRegistry`. `EditorValidation` uses this same helper, so the
## pre-bake gate and the bake pipeline run one validator set instead of two
## lists that can drift apart. Host validators run after the built-ins.
static func create_default_validators() -> Array[BakeValidator]:
	var validators: Array[BakeValidator] = [
		DuplicateCellValidator.new(),
		SemanticOverlapValidator.new(),
		TopologyValidator.new(),
		SemanticCellValidator.new(),
		AuthoringBrushValidator.new(),
		MarkerPlacementValidator.new(),
		ConnectionPointValidator.new()
	]
	validators.append_array(ValidatorRegistry.get_registry().get_all())
	return validators


func get_validators() -> Array[BakeValidator]:
	return _validators


func run(context: RoomBakeContext) -> RoomBakeContext:
	for validator in _validators:
		validator.validate(context)
	return context

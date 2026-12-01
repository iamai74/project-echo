## Plugin-side data holder wrapping a Core `BakeReport` and the bake outcome.
##
## Captures the success flag, generated artifact paths and message so the
## dock can present results without knowing pipeline internals. No editor API
## calls and no validation rules live here.
@tool
class_name BakeResult
extends RefCounted


var success: bool
var report: BakeReport
var room_data_path: String
var runtime_path: String
var message: String
var has_artifacts: bool


func _init(success: bool, report: BakeReport, room_data_path: String, runtime_path: String, message: String) -> void:
	self.success = success
	self.report = report
	self.room_data_path = room_data_path
	self.runtime_path = runtime_path
	self.message = message
	self.has_artifacts = not room_data_path.is_empty() and not runtime_path.is_empty()

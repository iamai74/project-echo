## Plugin-side data holder wrapping a Core `BakeIssue`.
##
## Adds optional navigation fields (target node/path/description and a
## navigability flag) that the validation results panel will use to jump to
## the issue's source. No editor API calls and no validation rules live here.
@tool
class_name ValidationIssue
extends RefCounted


var bake_issue: BakeIssue
var type: BakeIssue.IssueType
var severity: BakeIssue.Severity
var message: String
var position: Vector2i
var target_node: Node = null
var target_path: NodePath = ""
var target_description: String = ""
var is_navigable: bool = false


func _init(bake_issue: BakeIssue) -> void:
	self.bake_issue = bake_issue
	self.type = bake_issue.type
	self.severity = bake_issue.severity
	self.message = bake_issue.message
	self.position = bake_issue.position

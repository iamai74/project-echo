## ValidationIssue unit tests.
##
## The class is a plain `RefCounted` with no editor-only dependencies, so it
## can be instantiated and tested in headless mode. These tests verify field
## copying from the wrapped `BakeIssue` and the navigation defaults.
extends GdUnitTestSuite


# --- Field copying ---

## `_init` copies type, severity, message and position from the BakeIssue.
func test_init_copies_bake_issue_fields() -> void:
	var bake_issue: BakeIssue = BakeIssue.new(
		BakeIssue.IssueType.BRUSH_INVALID,
		BakeIssue.Severity.ERROR,
		"BRUSH PLATFORM is not a valid brush",
		Vector2i(4, 7)
	)

	var issue: ValidationIssue = ValidationIssue.new(bake_issue)

	assert_object(issue.bake_issue).is_equal(bake_issue)
	assert_int(issue.type).is_equal(BakeIssue.IssueType.BRUSH_INVALID)
	assert_int(issue.severity).is_equal(BakeIssue.Severity.ERROR)
	assert_str(issue.message).is_equal("BRUSH PLATFORM is not a valid brush")
	assert_vector(issue.position).is_equal(Vector2i(4, 7))


# --- Defaults ---

## Navigation fields default to null/empty/false.
func test_navigation_fields_default() -> void:
	var bake_issue: BakeIssue = BakeIssue.new(
		BakeIssue.IssueType.UNKNOWN,
		BakeIssue.Severity.WARNING,
		"some warning",
		Vector2i(0, 0)
	)

	var issue: ValidationIssue = ValidationIssue.new(bake_issue)

	assert_object(issue.target_node).is_null()
	assert_bool(issue.target_path.is_empty()).is_equal(true)
	assert_str(issue.target_description).is_equal("")
	assert_bool(issue.is_navigable).is_equal(false)

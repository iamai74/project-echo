## 2026-12-14

- Coverage now counts every file under `addons/echo_world_editor/` toward the target and gate, including `plugin.gd` and its `tools/`, `ui/`, `configuration/` and `context/` directories. Those files keep their own `Editor tooling` area; the only remaining target exclusion is the host `scripts/editor/` bootstrapper.
- Regenerated the local baseline and reports from a green suite: 1440 cases, 95 suites, 0 failures / 0 errors; target 2714 / 3758 statements (72.2%), all measured files 2714 / 3798 (71.5%). Verified `python3 test/tools/coverage/run_coverage.py --enforce-gate` passes against the refreshed baseline.
- Updated `test/tools/README.md` for the new scope and baseline.

## 2026-12-10

- Fixed the coverage runner after the addon isolation: `addons/echo_world_editor/` is now measured (it holds the moved world authoring, bake and semantic code), instead of being silently dropped from the report and gate.
- Editor-only code (`scripts/editor/`, the addon plugin entry point and its tools/UI/configuration/context) is reported but excluded from the target percentage; stale `scripts/world/debug/` exclusion rules were removed. Gate messages now name the missing file.
- `debug/` is now fully out of coverage scope: its scripts are no longer instrumented or reported, and the debug area/exclusion rules were removed.
- Refreshed the local baseline from a green suite; verified `python3 test/tools/coverage/run_coverage.py --enforce-gate` passes at 2099 / 2221 target statements (94.5%).
- Updated `test/tools/README.md` for the new scope, policy and baseline.
- Review fixes: corrected the excluded-file counts and the `debug/scripts/actors/` path in `test/tools/README.md`; aligned the test improvement plan's baseline figures, feature usage and per-step status with the implemented steps; indexed the plan in `docs/README.md`; kept the touched test files `gdlint` clean.
- Resolved test improvement plan Step 8 (custom fuzzer review): built-in GdUnit4 fuzzers are sufficient for the current suite — the only fuzzer tests fuzz integer or `Vector2` domains, and enums (`AttackType`, `BrushType`, `MarkerType`) and layer/mask pairs appear only as fixed values, never as fuzzed inputs; no custom `Fuzzer` subclass was added. Recorded in `docs/testing/TEST_IMPROVEMENT_PLAN.md`; full suite re-run green (1364 cases, 0 errors, 0 failures, 23 skipped).

## 2026-12-08

- Implemented Stage S4 (Project Echo migration) of the addon isolation plan:
  - added `scripts/editor/echo_world_editor_bootstrap.gd` and `scripts/editor/plugin.cfg`, enabled in `project.godot` after `echo_world_editor`; the host bootstrapper injects `WorldSettings.tile_size` through `EditorConfig.set_cell_size()`, re-applies the shared config to the dock, supplies the host theme path/applyer, and keeps a no-op extension registration point
  - added addon-owned `configuration/theme_step_config.gd`; the host writes `theme_applyer` and `default_theme_path` once and clears them on exit, so the addon stays free of host references
  - review fixes: `ApplyDefaultThemeStep` now resolves the host theme config at run time instead of construction time, so the default pipeline built during plugin startup receives the theme; the bootstrapper now finds the addon plugin where Godot actually puts editor plugins (children of `EditorNode`), refreshes the dock cell-size label after injection, guards a missing `world_settings.tres`, and clears the theme callable on exit
- Verified: `godot --headless --editor --quit` clean with no bootstrap warning and the probe `found=true cell=32 theme=res://resources/themes/default/default_theme.tres applyer=true dock=true`; full GdUnit4 suite 1354 cases green (0 errors, 0 failures, 23 skipped); `gdlint` clean for the changed addon, host and test files.
- Updated `docs/world_editor/architecture/Addon_Isolation_Implementation_Plan.md`, `docs/world_editor/architecture/Addon_Extension_Architecture.md` and `docs/world_editor/World Editor Architecture.md`.

## 2026-12-07

- Implemented Stage S3 (validator, bake step and processor extension APIs) of the addon isolation plan:
  - added `BakeStepRegistry` (addon root script): `register(id, step, after, before)`, `get_step`, `get_ordered_steps`, `init`/`get_registry`/`reset`; steps are ordered by `after`/`before` constraints then registration order, duplicate registration warns and overwrites, and a constraint that references an unknown step id is ignored with a warning
  - `BakePipeline.new()` appends the registered steps after its built-in steps, so the default pipeline runs host steps; `custom_steps` still replaces the whole pipeline
  - `ValidateStep` and `EditorValidation` now share one default validator set through `ValidateStep.create_default_validators()`: the seven built-in validators followed by everything registered in `ValidatorRegistry`
  - `EditorBakeOrchestrator` accepts an optional `custom_steps` array that builds a full custom pipeline; it wins over an injected pipeline with a warning
  - review fixes: `EditorValidation` now builds its semantic data with the same built-in processor set as `BakePipeline` (it previously baked wall cells only), so platform and background issues reach the pre-bake gate; `BakeProcessorRegistry.create_default()` is the single factory for both
  - review fixes: `PostBakeTopologyProcessor` clears its position map on every `execute()`, so a processor reused for the platform and wall layers no longer treats the previous layer as neighbours (this produced spurious wall corner mismatches whenever a wall touched a platform)
  - review fixes: removed the stale `ValidatorRegistry`/`BakeStepRegistry` doc claims about registry wiring and plugin lifecycle; the new registry tests now await the GdUnit error assertions so they really check the warnings and errors
- Verified: full GdUnit4 suite 1352 cases green (0 errors, 0 failures, 23 skipped); `gdlint` clean for the changed addon and test files; `godot --headless --editor --quit` parses the project without errors; a headless probe of `debug/scenes/world/bake/test_scene_for_bake.tscn` reports the same `Platform brushes overlap` error from pre-bake validation and from the bake pipeline.
- Updated `docs/world_editor/World Editor Architecture.md`, `docs/world_editor/architecture/Addon_Extension_Architecture.md` and `docs/README.md`.

## 2026-12-06

- Implemented Stage S1 (boundary: remove addon → host dependencies) of the addon isolation plan:
  - `plugin.gd` constructs `EditorConfig.new()` with the addon default instead of reading `World.settings.tile_size`, so the addon initializes in a clean project
  - `EditorConfig` gained `set_cell_size()`; the host injects its tile size after construction, while non-positive values are ignored with a warning
  - `ApplyDefaultThemeStep` no longer hardcodes `res://resources/themes/default/default_theme.tres`; `default_theme_path` defaults to `""` and the step warns and skips theme application when the path or the injected `theme_applyer` is unset
  - review fixes: the host debug bake now sets `default_theme_path` explicitly (it previously relied on the removed addon constant), and `docs/world/bake-pipeline.md`, `docs/world/themes.md`, `docs/world/world-authoring.md` and `docs/architecture/resources-catalog.md` now describe the host-configured theme step
- Verified: full GdUnit4 suite 1272 cases green (0 errors, 0 failures, 23 skipped); `gdlint` clean for the changed addon, debug and editor test files; grep of the addon for `World`, autoloads, `res://resources/`, `res://scripts/` and `res://scenes/` returns no matches. The overridable `SaveRoomDataStep.output_root` path convention remains as documented in the audit.
- Updated `test/unit/bake/test_bake_steps.gd`, `test/unit/editor/test_editor_config.gd`, `test/unit/theme/test_theme_applyer.gd` and `test/integration/bake/test_marker_connection_integration.gd` for the new defaults.

## 2026-12-04

- Implemented Stage S4 (generic brushes + descriptor-driven tools) of the addon isolation plan:
  - `BrushDescriptor` now carries an optional `brush_script: Script` and a stable `type_id: String`. The field is named `brush_script` because `script` is a native `RefCounted` member that GDScript cannot redefine
  - `BrushTool`, `MarkerTool` and `ConnectionTool` no longer `preload()` host brush scripts; a registered `brush_script` takes precedence over the addon built-in brush, and a script that cannot be instantiated makes the type non-creatable
  - review fixes: `BrushTool.get_brush_script()` now honours descriptor overrides for built-in types (previously it returned the built-in first, so a custom script registered on a built-in type was ignored); `get_brush_script()` was split to satisfy the 6-return lint limit; marker/connection script resolution now rejects non-instantiable scripts
  - added `test/fixtures/brushes/` subclasses and coverage for descriptor script precedence in all three tools; cleaned the `gdlint` failures introduced by the new descriptor tests
- Verified: headless project parse clean; full GdUnit4 suite 1264 cases green (0 errors, 0 failures, 23 skipped); `gdlint` clean for the changed addon files and editor tests.
- Updated the addon isolation plan status and S4 API (including the `brush_script` name), `10-addon-isolation.md` and `Addon_Extension_Architecture.md`.
- Implemented Stage S3 (generic validators + `ValidatorRegistry`) of the addon isolation plan:
  - `BakeValidator` and the seven generic validators (`AuthoringBrushValidator`, `MarkerPlacementValidator`, `ConnectionPointValidator`, `DuplicateCellValidator`, `SemanticOverlapValidator`, `SemanticCellValidator`, `TopologyValidator`) now live in `addons/echo_world_editor/validation/validators/`; the host copies under `scripts/world/bake/bake_validator/` are removed and no host script path is referenced
  - added `ValidatorRegistry`, an addon-owned static singleton that maps a name to a `BakeValidator`: `register`/`get_validator`/`get_all`/`init`/`get_registry`/`reset`, duplicate registration warns and keeps the last validator, invalid input logs an error, surrounding whitespace is trimmed. `get` is deliberately named `get_validator` because it cannot override `Object.get(StringName) -> Variant`
  - `ValidateStep` defaults to the seven addon validators again, so the default `BakePipeline` validates without host injection
  - added `test/unit/editor/test_validator_registry.gd`; restored the default-list coverage in `test/unit/bake/test_validate_step.gd` and removed the temporary validator injection from `test/integration/bake/test_marker_connection_integration.gd`
- Verified: full GdUnit4 suite 1258 cases green (0 errors, 0 failures, 23 skipped); `gdlint` clean for the changed files.
- Updated the addon isolation plan status and S3 API, the extension architecture's validator registration signature, `architecture/project-structure.md`, `README.md` and `world_editor/World Editor Architecture.md`.

## 2026-12-03

- Implemented Stage S1 (generic foundation types) of the addon isolation plan:
  - `SemanticBrush`, the built-in brushes (`SpatialBrush`, `PlatformBrush`, `WallBrush`, `BackgroundBrush`, `MarkerBrush`, `ConnectionPointBrush`, `VolumeBrush`), `RoomAuthoring`, `BrushCollector`/`BrushCollection` and the generic semantic model now live under `addons/echo_world_editor/`; the host copies are removed and no host script path is preloaded
  - `SemanticBrush` no longer reads `World.settings.tile_size`; grid conversions accept a tile size and drawing uses the brush's own `tile_size`
  - brush labels no longer reference `ThemeDB`: they use an injected `label_font` or the viewport theme font and are skipped when no font is available
  - fixed `get_outline_width()` (3.0 selected / 2.0 otherwise) and re-enabled its test; added coverage for explicit tile-size conversions
  - restored the original `.uid` identity of the moved brush scripts and pointed the checked-in bake fixture and debug scene at the addon paths
- Verified: headless project parse clean; full GdUnit4 suite 1243 cases green (0 errors, 0 failures, 23 skipped); `gdlint` clean for `addons/echo_world_editor/` and `test/unit/editor/`.
- Updated `world_editor/architecture/Addon_Isolation_Implementation_Plan.md`, `world_editor/architecture/10-addon-isolation.md` and `world/semantic-tiles.md`.

## 2026-12-02

- Implemented and verified the Echo World Editor Bake Integration milestone:
  - the dock has a Bake section with a Bake button, status label, generated artifact paths, an "Open generated scene" button and an overwrite confirmation dialog
  - `EditorBakeOrchestrator` computes the expected artifact paths, rejects an unsaved room before the pipeline runs, runs the default Core `BakePipeline` synchronously and frees the intermediate runtime node; `BakeResult` carries the report, paths and message
  - the pre-bake gate reuses `is_validation_safe_to_bake()`; bake-time issues are adapted by `ValidationAdapter` into the existing validation panel
  - existing artifacts trigger an overwrite confirmation before baking, and generated `.tscn` files can be opened in the inspector
  - no `scripts/world/` changes; the plugin remains a thin caller of Core and introduces no second bake system
  - added `test/unit/editor/test_bake_result.gd`, `test_editor_bake_orchestrator.gd`, `test_editor_dock_bake.gd` and `test_plugin_bake_integration.gd`; full suite 1242 cases green; `gdlint` clean
- Review fixes: unsaved rooms no longer write `_room_data.tres` / `_runtime.tscn` into the production root; "Bake completed with issues" is now reachable; opening a generated scene guards an empty or missing path.
- Updated `world_editor/World Editor Architecture.md`, `README.md`, the bake integration plan and added `world_editor/verification/09_bake_integration_verification.md`.

## 2026-11-27

- Implemented the Echo World Editor Connection Editing milestone:
  - `ConnectionTool` places `ConnectionPointBrush` nodes at a grid-snapped position with the side chosen in the dock, a side-aware preview (an orientation-violating size is drawn in the invalid colour) and undo/redo
  - the dock has a `Connection` tool button, a `ConnectionPlacement` side picker and a separate Connection Properties editor for the selected connection point's `side`, `connection_id` and `size`
  - `Tool.selection_changed` now carries the selected `SemanticBrush`; `SelectTool` and `ConnectionTool` route markers and connection points to the dock, and tool switches or leaving authoring mode clear the selection
  - dock property edits re-run validation through the `marker_edited` and `connection_edited` signals
  - `EditorValidation` runs `ConnectionPointValidator` on data built by `BakeConnectionsStep`, so connection rules surface in the dock without duplicating Core logic
- Added `ConnectionSideOptions` and headless tests for the connection tool, side options, selection forwarding and connection validation. Review fixes: emit the placed connection on `selection_changed`, wire dock edits to validation, return registration success instead of tracking a freed brush, and move dock signals into `gdlint` order.
- Updated `world_editor/World Editor Architecture.md` and the connection editing plan.

## 2026-11-26

- Implemented the Echo World Editor Marker Editing milestone:
  - `MarkerTool` places `MarkerBrush` nodes of the selected `MarkerType.Value` at a grid-snapped position, with a type-coloured preview, undo/redo and `can_create()` rejecting out-of-range types
  - the dock has a `MarkerPlacement` type picker and a separate Marker Properties editor for `marker_type`, `content_id` and `marker_id`; the two pickers are separate controls so choosing a placement type never edits a selected marker
  - property edits use `EditorUndoRedoManager` with `MERGE_ENDS`, so consecutive keystrokes merge into one undo step
  - `Tool.selection_changed` carries the selected marker to the dock; `ToolController` announces an empty selection when the active tool changes or authoring mode ends
  - `EditorValidation` runs `MarkerPlacementValidator` on data built by `BakeMarkersStep` and `WallBakeProcessor`, so the plugin does not duplicate bake logic; marker size is reported once
- Added marker, selection-forwarding and marker-validation cases to `test/unit/editor/` (1006 headless cases pass) and kept `gdlint` clean for the addon and editor tests.
- Updated `world_editor/World Editor Architecture.md` and the marker editing plan.

## 2026-11-22

- Implemented and verified the Echo World Editor Brush Registry milestone:
  - `BrushDescriptor` holds editor metadata for a brush type: display name, category, icon path, creation capability and validator names
  - `BrushRegistry` registers, looks up, enumerates and filters descriptors by `SemanticBrush.BrushType`
  - `BrushRegistry.init()` registers the five built-in brush types and is safe to repeat; `reset()` drops the singleton on plugin disable
  - default descriptors use capitalised enum names (`"Platform"`, `"Connection Point"`) and the `"Uncategorized"` category
  - registration rejects null, `UNKNOWN` and mismatched descriptors; duplicate registration warns and keeps the last descriptor
  - plugin calls `BrushRegistry.init()` before creating tools and `BrushRegistry.reset()` on disable
- Added `test/unit/editor/test_brush_registry.gd` with 18 headless GdUnit4 cases and kept `gdlint` clean.
- Updated `world_editor/World Editor Architecture.md`, `world_editor/Editor Extensibility.md`, `README.md` and the Brush Registry plan; added `world_editor/verification/04_brush_registry_verification.md`.
- Clarified that the registry is editor metadata only: a genuinely new brush type still requires Core changes to `BrushType`, collection and baking.

## 2026-11-21

- Implemented and verified the Echo World Editor Editor Configuration milestone:
  - `EditorConfig` reads the authoritative cell size from the injected `WorldSettings` and wraps user-local `EditorSettings` for the `show_grid`, `snap_enabled` and `show_preview` preferences
  - the plugin injects `World.settings` into the dock's config; the dock shows the cell size and syncs its check buttons with `set_pressed_no_signal()`, so only a user toggle writes a preference
  - added editor unit tests for cell-size resolution and dock scene authoring; editor-only cases are skipped headless and covered by the editor-context verification
  - added preference persistence and no-duplicate-dock checks to the verification record
- Updated `world_editor/Editor Configuration.md` with the implemented storage and ownership decisions, and indexed the milestone in `README.md` and `World Editor Architecture.md`.

## 2026-11-19

- Implemented and verified the Echo World Editor Plugin Foundation milestone:
  - `addons/echo_world_editor/`: `EditorPlugin`, `EditorContext` scene classification and a display-only `EditorDock`
  - dock tracks scene changes through the Godot 4.7 `scene_changed` and `scene_closed` signals; `remove_dock` is paired with `queue_free`
  - tests under `test/unit/editor/` cover the three scene states and the dock status text
- Documented `addons/echo_world_editor/` as the single project-owned exception to the "no project code in `addons/`" rule in `architecture/project-structure.md` and `AGENTS.md`.
- Indexed the `world_editor/` documentation in `README.md` and recorded the implemented milestone in `world_editor/World Editor Architecture.md`.
- Added the Plugin Foundation verification record, including the `edited_scene_changed` correction.

## 2026-11-14

- Marker and connection point pipeline fully implemented:
  - `room-data.md`: version 2 schema with `room_bounds`, `geometry_bounds`, `markers`, `connections`; v1 compatibility documented
  - `connection-points.md`: authoring with `ConnectionPointBrush`, baking with `BakeConnectionsStep`, validation with three new validators
  - `bake-pipeline.md`: 10 steps including `bake_markers` and `bake_connections`; 7 validators including the three new ones
  - `world-authoring.md`: both `MarkerBrush` and `ConnectionPointBrush` listed as implemented
  - `semantic-tiles.md`: marker layer uses `MarkerData` and `MarkerType.Value`
  - `resources-catalog.md`: added `MarkerData`, `MarkerType`, `ConnectionSide`, `RoomBounds`, `GeometryBounds` entries
  - `README.md`: status updated
  - `CHANGELOG.md`: this entry
  - `implementation plan`: status changed from `Proposal` to `Implemented`
- Specified a planned `@tool RoomAuthoring` root that owns `room_bounds: Rect2i` in grid cells as the only logical room-size source.
- Separated the planned `RoomData.room_bounds` (logical playable rectangle) from `RoomData.geometry_bounds` (platform-plus-wall extent); the legacy `bounds` field is planned to keep geometry semantics through read-only version 1 loading.
- Defined the marker placement point as the lower-edge midpoint of its top-left cell at `(16, 32)` for a 32px tile.
- Required explicit, room-local, unique connection IDs with no bake-time generation.
- Required disabled brushes to remain collected but be skipped by every bake and validation consumer, with the spatial filter owned by the `BakeProcessor` implementations.
- Updated `docs/world/world-authoring.md`, `docs/world/room-architecture.md`, `docs/world/room-data.md`, `docs/world/connection-points.md` and `docs/world/semantic-tiles.md` with the planned contracts and current limitations.

## 2026-11-07

- Added the project-local coverage runner under `test/tools/coverage/` with JSON, LCOV, text and HTML reports.
- Recorded the reproducible post-Phase 1 baseline: 71.5% measured across all source files, 75.6% target scope.
- Documented the coverage command, scope, outputs and gate policy; Phase 0 is complete.
- Added coverage regression gate support (informational by default).

## 2026-11-06

- Refreshed the documentation index and project status.
- Aligned the architecture overview, actor, components, state machine, combat, AI and glossary documents with the current implementation.
- Documented current prototype limitations explicitly instead of describing planned behaviour as complete.
- Updated the project structure and resource catalogs.
- Reworked the world documentation: overview, room architecture, room data, semantic tiles, authoring and bake pipeline.
- Added `docs/world/themes.md` covering theme assets, the theme build pipeline and theme application.
- Updated connection-point and world-generation documentation to reflect implemented data types versus planned systems.
- Fixed stale cross-document links and aligned ADR terminology with the baked `ConnectionData` type.

## 2026-07-17

- Added documentation structure.
- Added Architecture Overview.
- Started World Authoring documentation.

# World Editor Architecture

## 1. Purpose

`Echo World Editor` is a Godot Editor plugin for authoring rooms in Project Echo.

It provides editor-facing tools for creating, selecting, configuring, validating, and baking room-authoring objects. It reuses the existing World Authoring Core and Bake Pipeline rather than reimplementing their domain logic.

The plugin is an authoring interface, not a second runtime or bake framework.

### Implementation status

Milestone 1, **Plugin Foundation**, is implemented:

- `addons/echo_world_editor/` registers an `EditorPlugin` with a display-only dock.
- The dock classifies the edited scene as an authoring room, an unsupported scene, or no scene.
- Scene changes are tracked through the `EditorPlugin.scene_changed` and `scene_closed` signals.
- The dock is registered with `add_dock()` and freed by the plugin on disable.

Milestone 2, **Editor Configuration**, is implemented:

- `EditorConfig` wraps user-local `EditorSettings` for the `show_grid`, `snap_enabled` and `show_preview` preferences.
- The plugin injects `World.settings` into `EditorConfig`; the dock shows the authoritative cell size and exposes the three preferences as check buttons.
- Syncing the dock uses `set_pressed_no_signal()`, so only a user toggle writes a preference.
- The addon never writes `WorldSettings` or any project Resource.

Milestone 3, **Tool System**, is implemented:

- `Tool`, `ToolContext` and `ToolController` are plain `RefCounted` objects owned by the plugin.
- The plugin forwards 2D viewport input and draw requests to the active tool and notifies it about scene changes.
- A tool reports a completed scene edit through `Tool.edited`, which `ToolController` forwards to the plugin.
- The GUI verification steps are recorded but have not been observed by a human.

Milestone 4, **Brush Registry and Extension API**, is implemented:

- `BrushDescriptor` and `BrushRegistry` are plain `RefCounted` objects in the addon.
- The registry maps the five built-in `SemanticBrush.BrushType` values to editor metadata: display name, category, icon path, creation capability and validator names.
- `BrushRegistry.init()` registers the built-ins when the plugin is enabled; `get_descriptor()` returns a default descriptor for unregistered types so callers never receive `null`.
- The registry is editor metadata only. Adding a genuinely new brush type still requires Core support: a `BrushType` value, collection handling and bake support.

Milestone 5, **Brush Editing**, is implemented:

- `SelectTool` selects a brush by clicking it, moves it by dragging in world space with optional grid snapping, and deletes it with the Delete key. Selection reuses the brush's existing `selected` property and its outline feedback.
- `BrushTool` places brushes of the type chosen in the dock at a grid-snapped position, with a viewport placement preview in the brush's colour. Placement, move and delete are registered with `EditorUndoRedoManager`.
- `EditorValidation` runs the Core `AuthoringBrushValidator` after an edit and turns a failed `SemanticBrush.is_valid_brush()` into a report issue; it does not re-implement brush rules.
- The dock exposes Select/Brush tool buttons and a brush type picker whose item ids are the brush types (`BrushTypeOptions`).
- `ToolController` deactivates the active tool outside authoring scenes and restores it when an authoring scene becomes active again.
- The tools, the dock wiring and `EditorValidation` have headless GdUnit4 coverage. Clicking, dragging, live undo/redo and the picker inside the real editor have not yet been observed by a human; see the Stage 5 verification record.

Milestone 6, **Marker Editing**, is implemented:

- `MarkerTool` places `MarkerBrush` nodes of the type chosen in the dock at a grid-snapped position, with a type-coloured placement preview and undo/redo. Out-of-range marker types are rejected before a brush is created.
- The dock has a `MarkerPlacement` picker for the type of the next marker and a separate Marker Properties section for the selected marker's `marker_type`, `content_id` and `marker_id`.
- Property edits go through `EditorUndoRedoManager` with `MERGE_ENDS`, so typing an id leaves one undo step instead of one per keystroke.
- `SelectTool` and `MarkerTool` report the selected marker through `Tool.selection_changed`, which `ToolController` forwards to the dock. Switching tools or leaving an authoring scene announces an empty selection, so the property editor never edits a marker the active tool does not track.
- `EditorValidation` now also runs `MarkerPlacementValidator`. The semantic data it validates is built by the Core `BakeMarkersStep` and `WallBakeProcessor`, so the plugin still does not duplicate bake logic. Marker size is reported once.
- The tools, the dock wiring, `MarkerTypeOptions`, the selection forwarding and the validation chain have headless GdUnit4 coverage. Clicking, live undo/redo and the dock sections inside the real editor have not yet been observed by a human.

Milestone 7, **Connection Editing**, is implemented:

- `ConnectionTool` places `ConnectionPointBrush` nodes at a grid-snapped position with the side chosen in the dock, a side-aware placement preview (an orientation-violating size is drawn in the invalid colour) and undo/redo.
- The dock has a `Connection` tool button, a `ConnectionPlacement` side picker and a separate Connection Properties editor for the selected connection point's `side`, `connection_id` and `size`.
- `Tool.selection_changed` now carries the selected `SemanticBrush`, so `SelectTool` and `ConnectionTool` route both markers and connection points to the dock; switching tools or leaving an authoring scene announces an empty selection.
- Property edits go through `EditorUndoRedoManager` with `MERGE_ENDS`, and the dock's `marker_edited` and `connection_edited` signals re-run validation.
- `EditorValidation` now also runs `ConnectionPointValidator` on data built by `BakeConnectionsStep`; connection rules (side, size, orientation, bounds, edge contact, id and overlap) surface in the dock without duplicating Core logic.
- The tools, `ConnectionSideOptions`, selection forwarding and the connection validation chain have headless GdUnit4 coverage. Clicking, live undo/redo and the dock sections inside the real editor have not yet been observed by a human.

Milestone 8, **Validation UI**, is implemented:

- `ValidationAdapter` turns Core `BakeIssue`s into `ValidationIssue` records and resolves each one to its source `SemanticBrush` by grid position, using the message prefix as a type hint. Cell-level issues (duplicate cell, overlap, topology, semantic cell) stay non-navigable.
- The adapter also owns severity presentation and the author-facing `is_safe_to_bake` check: a room is safe when the last run has no ERROR or FATAL issues. `BakePipeline` itself only stops on FATAL, so Stage 9 decides whether errors also block.
- The dock's Validation Results panel lists every issue with severity, message and grid position, shows an empty state and a safe-to-bake chip, exposes a Revalidate button, and clears when the scene changes or is not an authoring room.
- Clicking "Go" selects the responsible brush and centres the 2D viewport on the issue cell. Cell-level issues centre the viewport without a selection.
- `EchoWorldEditorPlugin.is_validation_safe_to_bake()` exposes the last run for the Stage 9 bake gate. Validation rules stay in Core and `EditorValidation` remains the single entry point.
- The adapter and result model have headless GdUnit4 coverage. The dock panel and the real viewport centring still need a human pass in the editor; see the Stage 8 verification record.

Milestone 9, **Bake Integration**, is implemented:

- The dock has a Bake section with a Bake button, status label, generated artifact paths, an "Open generated scene" button and an overwrite confirmation dialog.
- `EditorBakeOrchestrator` computes the expected artifact paths from the room's scene file path, then builds a `RoomBakeContext` with only `room` and `report` set and runs the default Core `BakePipeline` synchronously. All collection, semantic processing, validation, building, theming and saving stay in Core; the plugin does not recreate steps or introduce a second bake system.
- An unsaved room fails before the pipeline runs, so no artifact with an empty basename is written into the production output root. The intermediate `runtime_room` node is freed after the pipeline has packed and saved it.
- `BakeResult` carries the success flag, the Core `BakeReport`, the two artifact paths and a message. `success` means no FATAL issue stopped the pipeline; warnings and errors are presented as "Bake completed with issues".
- The pre-bake gate reuses Stage 8's `is_validation_safe_to_bake()`. Bake-time issues from the pipeline report are adapted by `ValidationAdapter` and shown in the existing validation panel, so authoring-time and bake-time issues share one surface.
- Existing artifacts trigger an overwrite confirmation before baking; partial outputs after a failure are reported but never auto-deleted.
- The orchestrator, result model and dock/plugin structure have headless GdUnit4 coverage. Live editor interaction (button click, overwrite dialog, opening the generated scene) still needs a human pass; see the Stage 9 verification record.

Addon isolation stages S1–S4 of the implementation plan are implemented: the generic semantic model, brushes, bake pipeline, builders and validators live in `addons/echo_world_editor/`, and the addon owns `BrushRegistry`, `ValidatorRegistry` and `BakeStepRegistry` as the host extension points. `ValidateStep` and `EditorValidation` share one validator set (the seven generic validators plus host registrations) and the same built-in processor set, and the default `BakePipeline` runs registered host steps after its built-in steps. The host bootstrapper (`scripts/editor/echo_world_editor_bootstrap.gd`) injects the project cell size, re-applies the config to the dock, and supplies the host theme path/applyer through `ThemeStepConfig`; see `docs/world_editor/architecture/Addon_Isolation_Implementation_Plan.md`.

The dock builds on Godot's `EditorDock` class, which is marked experimental in Godot 4.7 and may change in future engine versions.

See `docs/world_editor/implementation/01_Plugin_Foundation_Verification.md`, `docs/world_editor/implementation/02_Editor_Configuration_Verification.md`, `docs/world_editor/verification/03_tool_system_verification.md`, `docs/world_editor/verification/04_brush_registry_verification.md` and `docs/world_editor/verification/05_brush_editing_verification.md` for the verification records. The marker and connection editing plans and their manual checks are in `docs/world_editor/implementation/06_marker_editing_plan.md` and `docs/world_editor/implementation/07_connection_editing_plan.md`. The validation UI plan and its verification record are in `docs/world_editor/implementation/08_validation_ui_plan.md` and `docs/world_editor/verification/08_validation_ui_verification.md`. The bake integration plan and its verification record are in `docs/world_editor/implementation/09_bake_integration_plan.md` and `docs/world_editor/verification/09_bake_integration_verification.md`.

## 2. Goals

- Provide a convenient 2D authoring workflow inside Godot Editor.
- Reuse existing brush, marker, connection-point, validation, and bake implementations.
- Separate editor interaction from room data and bake logic.
- Support built-in and project-specific brush types.
- Keep editor configuration centralized and independent of hard-coded values.
- Preserve normal Godot scene editing, saving, undo, and redo behavior where applicable.

## 3. Non-goals for the initial implementation

- Building a standalone level editor.
- Replacing Godot's Scene, Inspector, or 2D Viewport.
- Moving Bake Pipeline logic into the plugin.
- Implementing a general-purpose third-party plugin marketplace or dynamic module loader.
- Implementing world generation.
- Changing runtime room architecture or the meaning of existing room data.
- Supporting arbitrary external extensions before the built-in workflow is stable.

## 4. Architectural boundaries

The system is divided into three conceptual layers.

```text
┌────────────────────────────────────────────┐
│              Godot Editor                  │
│                                            │
│  Echo World Editor plugin                  │
│  ├── UI / Dock / toolbar                    │
│  ├── Viewport interaction                  │
│  ├── Tool system                           │
│  ├── Brush registry                        │
│  ├── Editor context                        │
│  └── Editor configuration                  │
└─────────────────────┬──────────────────────┘
					  │ uses
┌─────────────────────▼──────────────────────┐
│           World Authoring Core             │
│                                            │
│  Brushes / markers / connection points     │
│  Brush collection                          │
│  Semantic data                              │
│  Validators                                │
│  Bake Pipeline                             │
└─────────────────────┬──────────────────────┘
					  │ produces
┌─────────────────────▼──────────────────────┐
│              Runtime artifacts             │
│                                            │
│  Runtime Room scene (.tscn)                │
│  Room data (.tres)                         │
│  TileSet / theme-applied visuals            │
└────────────────────────────────────────────┘
```

### 4.1 EditorPlugin responsibility

The plugin is responsible for:

- Registering and unregistering editor UI and editor integrations.
- Providing an authoring Dock and, when needed, toolbar controls.
- Determining which scene is currently being edited.
- Handling user interaction in the 2D viewport.
- Creating, selecting, moving, and configuring authoring objects.
- Displaying previews and authoring overlays.
- Managing editor-facing tool and brush registration.
- Calling Core validation and bake entry points.
- Presenting validation and bake reports.

### 4.2 World Authoring Core responsibility

Core remains responsible for:

- Brush and marker data models.
- Connection-point data model and compatibility rules.
- Collecting authoring objects from a room.
- Converting authoring objects into semantic room data.
- Validating room data and authoring constraints.
- Building runtime room scenes and resources.
- Applying themes and producing bake artifacts.

The plugin must not duplicate these rules. If a rule is needed by both editor UI and baking, it belongs in Core or in a shared domain layer.

### 4.3 Runtime responsibility

Runtime artifacts must not depend on editor-only classes or plugin availability. A baked room must remain loadable and usable when the editor plugin is disabled.

## 5. Important terminology

### Tool

A Tool defines an interaction mode in the editor: selection, brush placement, transformation, and similar operations.

Examples:

- `SelectTool`
- `BrushTool`
- `TransformTool`

A Tool handles user input and coordinates editing operations. It is not itself a room object.

### Brush / authoring object

A Brush is an authoring object placed in the editable room. It carries domain data consumed by the World Authoring Core.

Examples include:

- `PlatformBrush`
- `WallBrush`
- `BackgroundBrush`
- gameplay marker brushes
- connection-point authoring objects

A Brush is not the same thing as a Tool. The Brush Tool may create several different brush types.

### Descriptor

A descriptor is editor-facing metadata describing how a brush type is presented and created: stable identifier, display name, category, icon, scene or class reference, and optional editor capabilities.

A descriptor should not become a second source of domain truth. Domain properties remain on the brush/data model.

## 6. Tool and brush architecture

The initial conceptual structure:

```text
EchoWorldEditorPlugin
├── EditorContext
├── EditorSettings
├── EditorDock
├── ToolController
│   ├── SelectTool
│   ├── BrushTool
│   └── TransformTool
└── BrushRegistry
	├── PlatformBrush descriptor
	├── WallBrush descriptor
	├── BackgroundBrush descriptor
	├── Marker brush descriptors
	└── Connection point descriptor
```

Do not implement all of these classes in the Foundation milestone. Introduce abstractions only when a concrete step needs them.

### 6.1 Extension principle

The editor should allow additional brush types to be registered without modifying the central UI for every new type.

For the first version, support registration of built-in and project-local brush descriptors through a controlled API.

Do not implement dynamic code loading, third-party package management, or a complex extension lifecycle in the initial release.

A future custom brush should be able to provide:

- Stable identifier.
- Display name and category.
- Icon or fallback icon.
- Brush class or creation factory.
- Optional editor-specific preview/configuration behavior.
- Any required validation or bake integration through Core contracts.

The editor must not assume that every brush is a platform, wall, or background brush.

### 6.2 Implemented editing tools

`SelectTool` and `BrushTool` are registered by the plugin and share the `ToolContext` created in `_enter_tree()`.

- `SelectTool` picks the topmost brush under the cursor, sets its existing `selected` property, moves it in world space while dragging, and deletes it. `selected` is a plain runtime property (not `@export`), so it is not saved into the scene file.
- Viewport positions are converted with `EditorInterface.get_editor_viewport_2d().get_canvas_transform()`, so picking and dragging stay correct while the editor camera is panned, zoomed or rotated.
- `BrushTool` creates the brush type held in `current_brush_type`. The concrete `Script` per type comes from an explicit map because GDScript cannot instantiate a class from an enum value. The tool only offers types the `BrushRegistry` marks as creatable.
- Both tools register scene changes through `EditorUndoRedoManager` and report completion through `Tool.edited`.
- The dock's brush type picker stores the brush type as each item id (`BrushTypeOptions`), so index and type cannot drift apart.
- `EditorValidation` runs the Core `AuthoringBrushValidator` and converts a failed `SemanticBrush.is_valid_brush()` into a report issue. Brush-specific rules stay in Core.

Only the headless parts of these tools are covered by tests. Picking, dragging, the preview and live undo/redo are GUI behaviours that still need an observed editor pass.

## 7. Configuration

Editor settings are distinct from game/runtime settings.

Initial configuration candidates:

- Cell size (initial default: 32 × 32, subject to the project's authoritative world setting).
- Grid visibility.
- Grid snapping.
- Brush preview visibility.
- Marker preview visibility.
- Optional visual preferences.

The editor should obtain the authoritative cell size from the existing project/world configuration when that is the intended source of truth. Avoid introducing a second independent cell-size value that can silently disagree with `WorldSettings`.

If an override is supported later, define its precedence and validation explicitly.

Changing editor grid settings must not mutate existing room geometry, semantic data, TileSet resources, or runtime artifacts.

## 8. Scene editing and persistence

The plugin should create and edit the same authoring objects that the existing collector and Bake Pipeline understand.

Prefer Godot editor APIs for scene modifications so changes participate in the editor's undo/redo system and are saved as ordinary scene changes.

The plugin must:

- Avoid modifying unrelated nodes.
- Avoid editing baked runtime scenes when an authoring scene is expected.
- Clearly identify unsupported or invalid active scenes.
- Avoid silently creating duplicate authoring roots or duplicate objects.
- Respect ownership and scene persistence rules for nodes created by editor tools.

The exact authoring-scene identification rule must be based on existing project conventions, not guessed from a scene filename.

## 9. Undo/redo

All user-visible scene mutations performed by tools should be integrated with Godot's editor undo/redo facilities.

Examples:

- Create brush.
- Delete brush.
- Move brush.
- Change brush properties, where practical.

Transient UI state (active tool, selected palette item, hover preview) does not need scene undo history.

## 10. Validation and bake integration

The plugin calls existing Core entry points and presents their results.

- Validation rules remain in Core.
- Bake steps remain in Core.
- The plugin may initiate validation or baking and display reports.
- The plugin must not silently bypass fatal validation errors.
- Bake output paths and overwrite behavior must follow existing project conventions.
- The generic validators are addon-owned. Host validators are registered by name through `ValidatorRegistry` and run in both `EditorValidation` and the bake pipeline's `ValidateStep`; an explicit array passed to either constructor replaces that default set.
- Host bake steps are registered through `BakeStepRegistry` and run after the built-in pipeline steps. A host step that must run inside the built-in sequence (for example before `SaveRoomDataStep`) passes `custom_steps` to `BakePipeline` or `EditorBakeOrchestrator`.

## 11. Testing strategy

Use automated tests for deterministic, editor-independent logic:

- Settings defaults and validation.
- Brush descriptor and registry behavior.
- Tool state transitions, where they can be isolated.
- Existing Core collection, validation, and bake behavior.

Use Godot Editor integration/manual checks for:

- Plugin enable/disable lifecycle.
- Dock registration/removal.
- Active scene changes.
- Viewport input and drawing.
- Inspector integration.
- Undo/redo behavior.
- Saving and reopening edited authoring scenes.

Do not force editor UI tests into ordinary unit tests if the Godot editor environment makes them brittle. Record repeatable manual test steps.

## 12. Initial implementation order

1. Plugin Foundation.
2. Editor Configuration.
3. Tool System.
4. Brush Registry and Extension API.
5. Semantic Brush Editing.
6. Gameplay Marker Editing.
7. Connection Point Editing.
8. Validation UI.
9. Bake Integration.

The sequence may be adjusted when implementation reveals dependencies, but Core/domain logic must remain outside the plugin.

## 13. Architectural acceptance criteria

The architecture is considered respected when:

- The plugin can be disabled without breaking runtime scenes or Core tests.
- Existing Core classes remain usable without EditorPlugin.
- The plugin does not duplicate collection, validation, or bake logic.
- New brush types can be registered without rewriting central editor UI.
- Editor settings do not silently alter runtime data.
- Scene edits are saved as normal Godot scene changes and support undo/redo where applicable.

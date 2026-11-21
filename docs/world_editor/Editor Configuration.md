# Editor Configuration

**Status:** Implemented for the Editor Configuration milestone. Grid rendering, snapping and preview rendering are deferred to later milestones.

## 1. Purpose

Define how Echo World Editor stores and accesses editor-specific settings.

Settings control authoring interaction and presentation. They must not silently change runtime room data or game configuration.

## 2. Configuration ownership

The editor has one clear source for each setting.

- World/domain invariants are read from `WorldSettings` through the `World` autoload. The editor never writes them.
- Editor preferences are stored in `EditorSettings`, which is user-local and never modifies shared project content.
- An editor override of cell size is not implemented. If one is needed, its precedence and validation must be defined first.

There is no second source of truth for cell size. The addon reads `World.settings.tile_size` through `EditorConfig`; it does not declare a cell-size preference.

## 3. Implemented settings

| Setting | Owner | Storage | Default | Status |
|---|---|---|---:|---|
| Show grid | Editor preference | `EditorSettings` (`echo_world_editor/preferences/show_grid`) | `true` | Stored in the dock; rendering deferred |
| Snap to grid | Editor preference | `EditorSettings` (`echo_world_editor/preferences/snap_enabled`) | `true` | Stored in the dock; snapping deferred |
| Brush preview visible | Editor preference | `EditorSettings` (`echo_world_editor/preferences/show_preview`) | `true` | Stored in the dock; preview deferred |
| Marker preview visible | Editor preference | — | — | Planned |
| Grid appearance | Editor preference | — | — | Planned |
| Grid cell size | `WorldSettings` | `res://resources/world/world_settings.tres` | `32` | Read-only domain configuration |

Editor components reach these values through `EditorConfig`, the single access point instantiated by the plugin and passed to the dock.

Additional settings should be added only when a real workflow needs them.

## 4. Resource model

A `WorldEditorSettings` Resource is not used. Editor preferences are personal and live in `EditorSettings`, so toggling them cannot change a committed `.tres` or `.tscn`.

Cell size remains in the existing `WorldSettings` project Resource, which is the authoritative world configuration. A shared settings Resource would change collaboration semantics by making personal preferences project-wide; it is deferred unless shared authoring defaults become a requirement.

## 5. Validation

- Missing or wrong-typed editor preferences fall back to their documented defaults.
- `WorldSettings` currently has no property validation; validating cell dimensions belongs to world configuration, not to the editor preference layer.
- Invalid preferences must produce a safe fallback rather than a crash.

## 6. Runtime isolation

Changing editor preferences must not:

- Move existing brushes.
- Resize rooms.
- Rewrite semantic data.
- Change collision geometry.
- Change TileSet definitions.
- Modify baked runtime artifacts.

The editor writes only to user-local `EditorSettings`. `world_settings.tres`, authoring scenes and runtime artifacts are never modified by a preference change. Changing the authoritative world cell size is a project-level migration/configuration decision, not an ordinary visual editor preference.

## 7. Acceptance criteria

- Each setting has a documented owner and default.
- There is no accidental duplicate source of truth for cell size.
- Settings can be read by editor tools through one stable access point.
- Missing or invalid settings fail safely.
- Editor preferences do not mutate runtime content.

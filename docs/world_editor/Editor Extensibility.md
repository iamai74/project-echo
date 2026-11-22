# Editor Extensibility

## 1. Purpose

This document defines the intended extension direction for Echo World Editor and records what the Brush Registry milestone implemented.

The registry currently provides editor metadata for the five built-in brush types. It is not a general third-party extension system: the canonical identity is `SemanticBrush.BrushType`, a closed enum in Core. Adding a genuinely new brush type still requires Core changes to the enum, brush collection and bake support.

Future interfaces should be designed when a real custom brush or tool needs them, and validated against the Core contracts at that point.

## 2. Extension use cases

The editor should support:

1. Built-in brush types maintained with Project Echo.
2. Project-specific brush types used by this game.
3. Future editor tools that provide new interaction modes.
4. Optional editor-specific presentation for a brush without moving domain logic into the plugin.

Examples of possible future brushes:

- Trap brush.
- Boss spawn brush.
- Biome-specific authoring brush.
- Special interaction marker.

## 3. Brush descriptor

The registry registers a descriptor rather than making the UI depend on hard-coded brush classes.

The implemented `BrushDescriptor` contains:

- `brush_type`: canonical `SemanticBrush.BrushType` value.
- `display_name`: human-readable name for UI.
- `category`: grouping label such as `Spatial`, `Marker` or `Connection`.
- `icon`: optional path to an editor icon; empty means no icon.
- `can_create`: whether the editor may create brushes of this type.
- `validators`: optional validator names associated with the type.

Deferred descriptor fields:

- A stable identifier independent of `BrushType`.
- Brush class or factory.
- Preview provider.
- Editor-inspector customization hook.

The descriptor is editor metadata. It must not duplicate brush domain properties such as position, dimensions, marker payload or semantic traits.

## 4. Registration

The implemented registry supports:

- Registering built-in descriptors during plugin initialization through `BrushRegistry.init()`.
- Registering additional descriptors through `BrushRegistry.register_brush_type()`.
- Looking up a descriptor by `SemanticBrush.BrushType`.
- Enumerating descriptors by category through `get_descriptors_by_category()`.
- Detecting duplicate identifiers: the last registration wins and a warning is logged.
- Reporting invalid registrations: null descriptors, `UNKNOWN` and mismatched descriptor types are rejected with an error.
- Dropping the singleton through `BrushRegistry.reset()` when the plugin shuts down.

Not implemented:

- A stable identifier independent of the closed `BrushType` enum.
- Registering descriptors for types that Core does not know about.
- Automatic discovery of brush classes.

Registration is deterministic and explicit. It does not rely on filesystem scan order.

## 5. Creation and editing

Brush creation and editing are not implemented. The Brush Tool should work with registered brush descriptors when it is built, not with a hard-coded list of concrete brush types.

The created object must still be a normal authoring object understood by the World Authoring Core.

A project-specific brush should not require changes to:

- The central Dock layout.
- The generic Brush Tool.
- The collector, unless the new domain type genuinely requires Core support.
- Existing built-in brush implementations.

A new brush that needs new collection or bake behavior requires Core support. That behavior must not be hidden inside the editor extension.

## 6. Tool extensibility

Tool extensibility is a later capability than brush registration.

The initial release may use a fixed set of built-in tools. The architecture should avoid preventing future tool registration, but a general-purpose Tool Registry is not required until a real custom tool is needed.

## 7. Explicit non-goals

Do not implement initially:

- Dynamic loading of arbitrary external scripts.
- A package manager for brush extensions.
- Version negotiation between independently distributed extensions.
- Remote extension discovery.
- Arbitrary executable callbacks from resource data.
- A complex dependency injection framework.

## 8. Registry milestone status

| Criterion | Status |
|---|---|
| Built-in brushes are registered through the same mechanism as project-local brushes. | Implemented: `BrushRegistry.init()` uses `register_brush_type()`. |
| The UI discovers available brushes from the registry. | Not implemented: no brush UI or Brush Tool exists yet. |
| Duplicate or invalid registrations produce actionable errors. | Implemented: duplicates warn, invalid input errors. |
| Adding a project-specific brush does not require editing generic Brush Tool UI code. | Not yet testable: no Brush Tool exists. |
| Created objects remain compatible with existing Core collection and bake contracts. | Not yet testable: creation is not implemented. |

A truly new brush type still requires Core changes because `BrushType` is a closed enum. The registry does not remove that requirement.

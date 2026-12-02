# Semantic Tiles

> **Status:** In Progress
>
> **Last Updated:** 2026-11-14
>
> **Related:**
> - [room-architecture.md](room-architecture.md)
> - [room-data.md](room-data.md)
> - [world-authoring.md](world-authoring.md)
> - [bake-pipeline.md](bake-pipeline.md)
> - [ADR-006 — Introduce a Semantic Tile Layer](../adr/ADR-006-semantic-tile-layer.md)

---

# Purpose

Semantic data separates gameplay meaning from visual representation.

A visual tile does not determine gameplay behaviour. The same semantic layout can receive different visual themes without changing room topology.

---

# Motivation

Identical-looking tiles may represent different gameplay meanings, while different visual themes may present the same gameplay structure.

Semantic data exists so that:

- gameplay and collision do not depend on art;
- themes can change visuals without rebuilding gameplay;
- room analysis and validation can reason about meaning;
- world generation can consume gameplay structure rather than tile appearance.

---

# Semantic Model

Current semantic authoring data is held in `SemanticRoomData`:

```text
SemanticRoomData
├── spatial_layers : SpatialLayer
├── markers        : MarkerLayer
├── connections    : Array[ConnectionData]
└── volumes        : VolumeLayer
```

`SemanticRoomData` is a runtime `RefCounted` object used during baking. It is not saved directly.

---

# Spatial Layers

`SpatialLayer` groups cells by `SpatialType`:

```gdscript
enum SpatialType {
    PLATFORM,
    WALL,
    BACKGROUND
}
```

Current bake support:

| Spatial type | Brush | Processor | Baked into `RoomData` |
|--------------|-------|-----------|------------------------|
| `PLATFORM` | `PlatformBrush` | `PlatformBakeProcessor` | `platforms` |
| `WALL` | `WallBrush` | `WallBakeProcessor` | `walls` |
| `BACKGROUND` | `BackgroundBrush` | `BackgroundBakeProcessor` | `background` |

Platform and wall cells are topology cells. Background cells currently store only a position.

---

# Spatial Cells

## SemanticSpatialCell

Base cell type:

```gdscript
class_name SemanticSpatialCell
extends RefCounted

var cell: Vector2i
```

## SemanticSpatialTopologyCell

Adds computed topology:

```gdscript
class_name SemanticSpatialTopologyCell
extends SemanticSpatialCell

var topology: SpatialTopology
```

## SemanticSpatialPlatformCell

Adds platform traits:

```gdscript
class_name SemanticSpatialPlatformCell
extends SemanticSpatialTopologyCell

enum Trait {
    ONE_WAY,
    BREAKABLE,
}

var traits: Array[Trait] = []
```

Traits are currently carried through baking but are not yet consumed by runtime gameplay.

---

# Topology

`SpatialTopology` describes the cell's relationship to its neighbours:

```gdscript
class_name SpatialTopology
extends RefCounted

var shape: CellShape.Value
var corner: CellCorner.Value
```

## CellShape

```gdscript
enum Value { SINGLE, TOP, BOTTOM, LEFT, RIGHT, FULL }
```

## CellCorner

```gdscript
enum Value {
    TOP_LEFT,
    TOP_RIGHT,
    BOTTOM_LEFT,
    BOTTOM_RIGHT,
    TOP,
    BOTTOM,
    LEFT,
    RIGHT,
    ALL,
    NO
}
```

Topology is computed by `PostBakeTopologyProcessor` for `PLATFORM` and `WALL` layers only. It is then validated by `TopologyValidator` and `SemanticCellValidator`.

The resulting shape and corner are copied into `SemanticCell` in `RoomData`.

---

# Brushes

Semantic brushes are the authoring interface for semantic data.

```gdscript
@tool
class_name SemanticBrush
extends Node2D
```

Common properties:

- `enabled`;
- `size: Vector2i`;
- `priority: int`.

The brush converts its pixel position and size into grid coordinates using `World.settings.tile_size`.

A disabled brush is still collected and remains visible in the authoring scene, but every bake processor and validator skips it.

## Brush types

```gdscript
enum BrushType {
    UNKNOWN,
    PLATFORM,
    WALL,
    BACKGROUND,
    MARKER,
    CONNECTION_POINT,
}
```

Implemented brushes:

- `PlatformBrush` — supports `ONE_WAY` and `BREAKABLE` traits;
- `WallBrush`;
- `BackgroundBrush`.

`MarkerBrush` is implemented and baked by `BakeMarkersStep`. `VolumeBrush` remains a placeholder.

Brushes are `@tool` nodes for editor visualization only. They do not bake, construct runtime tiles or apply themes.

---

# Markers and Volumes

The semantic model reserves layers for:

## MarkerLayer

`MarkerLayer` groups markers by `MarkerType.Value` (`addons/echo_world_editor/semantic/marker_type.gd`). The enum is append-only so serialized integers keep their meaning.

```gdscript
enum Value {
    ENEMY_SPAWN,
    LOOT_SPAWN,
    CHECKPOINT
}
```

## VolumeLayer

```gdscript
enum VolumeType {
    MUSIC_ZONE,
    LIGHT_ZONE
}
```

Marker data is the typed `MarkerData { type, position, content_id, marker_id }` resource. Its `position` is the top-left grid cell of a one-cell marker square, and its placement point is the midpoint of the lower edge: `(16, 32)` at the current 32px tile size. No marker type has its own anchor, and no pixel position is serialized.

The marker layer uses `MarkerType.Value` (`addons/echo_world_editor/semantic/marker_type.gd`). The enum is append-only so serialized integers keep their meaning.

```gdscript
enum Value {
    ENEMY_SPAWN,
    LOOT_SPAWN,
    CHECKPOINT
}
```

Runtime volume data is `SemanticVolume { polygon, properties }`.

The marker layer is baked into `RoomData.markers`; the volume layer is not baked.

---

# Authoring to Runtime Flow

```text
Authored brushes
        │
        ▼
BrushCollector
        │
        ▼
SemanticRoomData
        │
        ├── PlatformBakeProcessor
        ├── WallBakeProcessor
        └── BackgroundBakeProcessor
        │
        ▼
PostBakeTopologyProcessor
        │
        ▼
Validators
        │
        ▼
RoomData
```

---

# Current Limitations

- Spatial `PLATFORM`, `WALL` and `BACKGROUND` data and marker data are baked; volume data is not.
- Volume data has a model type but no authoring/bake path. Marker data is baked.
- Platform traits are not yet used at runtime.
- Semantic data does not yet describe entities, hazards or scripted events.

---

# Related Documents

- [Room Architecture](room-architecture.md)
- [Room Data](room-data.md)
- [World Authoring](world-authoring.md)
- [Bake Pipeline](bake-pipeline.md)
- [ADR-006](../adr/ADR-006-semantic-tile-layer.md)

## TileSetBuildStep unit tests.
## Covers: step metadata, pure helpers, tile collection, tile mapping,
## texture loading, collision assignment, and error paths.
extends GdUnitTestSuite


const TILE_PACK_FIELDS := [
	"single",
	"single_all",
	"single_top",
	"single_bottom",
	"single_left",
	"single_right",
	"top",
	"bottom",
	"left",
	"right",
	"full",
	"top_left",
	"top_right",
	"bottom_left",
	"bottom_right",
]


## Non-default tile size used to verify the context override is honored.
## Smaller than the 32×32 source textures so the tiles are actually created,
## and different from World.settings.tile_size so a hardcoded size fails.
const OVERRIDE_TILE_SIZE := 16


## Forces TileSet.add_source() to fail by returning a null source.
class StepWithNullSource:
	extends TileSetBuildStep

	func _create_tile_source(_texture: Texture2D) -> TileSetAtlasSource:
		return null


# ── Step metadata ────────────────────────────────────────────────────

func test_get_display_name_returns_build_tileset() -> void:
	var step = TileSetBuildStep.new()
	assert_str(step.get_display_name()).is_equal("Build TileSet")


# ── Missing ThemeTileAssets adds fatal issue ─────────────────────────

func test_missing_theme_tile_assets_adds_fatal_issue() -> void:
	var step = TileSetBuildStep.new()
	var context = ThemeBuildContext.new()
	context.theme_name = "test_theme"
	context.report = ThemeBuildReport.new()
	# theme_tile_assets is null
	
	step.run(context)
	
	assert_bool(context.report.has_fatal()).is_true()
	assert_object(context.tileset).is_null()


# ── Tile collection helpers ──────────────────────────────────────────

func test_collect_all_tiles_includes_background_platform_walls() -> void:
	var step = TileSetBuildStep.new()
	var assets = ThemeTileAssets.new()
	var platforms := TileAssetsPack.new()
	var platform_single: Array[String] = ["p1"]
	platforms.single = platform_single
	assets.platforms = platforms
	var walls := TileAssetsPack.new()
	var wall_single: Array[String] = ["w1"]
	walls.single = wall_single
	assets.walls = walls
	var background: Array[String] = ["bg1", "bg2"]
	assets.background = background
	
	# Use a reflected call to access the private method
	var result: Array = step._collect_all_tiles(assets)
	
	assert_bool(result is Array).is_true()
	var categories: Array[String] = []
	for tile_info: Dictionary in result:
		categories.append(tile_info["category"])
	assert_array(categories).contains_exactly(["background", "background", "platform", "walls"])


func test_collect_all_tiles_duplicate_names_added_once() -> void:
	var step = TileSetBuildStep.new()
	var assets = ThemeTileAssets.new()
	assets.platforms = TileAssetsPack.new()
	assets.walls = TileAssetsPack.new()
	# Add duplicate background variants
	var background: Array[String] = ["bg1", "bg1", "bg2"]
	assets.background = background
	
	var result: Array = step._collect_all_tiles(assets)
	
	# "bg1" should appear only once
	var bg_count := 0
	for tile_info: Dictionary in result:
		if tile_info["name"] == "background_bg1":
			bg_count += 1
	assert_int(bg_count).is_equal(1)


# ── Tile packing helpers ─────────────────────────────────────────────

func test_pack_to_tile_infos_maps_pack_fields() -> void:
	var step = TileSetBuildStep.new()
	var pack = TileAssetsPack.new()
	var single: Array[String] = ["s1"]
	var top: Array[String] = ["t1"]
	var full: Array[String] = ["f1"]
	pack.single = single
	pack.top = top
	pack.full = full
	
	var result: Array = step._pack_to_tile_infos(pack, "platform")
	
	assert_int(result.size()).is_equal(3)
	
	var names: Array[String] = []
	for info: Dictionary in result:
		names.append(info["name"])
	
	assert_bool(names.has("platform_single_s1")).is_true()
	assert_bool(names.has("platform_top_t1")).is_true()
	assert_bool(names.has("platform_full_f1")).is_true()


# ── Background from map ─────────────────────────────────────────────

func test_build_background_from_map_preserves_variant_order() -> void:
	var step = TileSetBuildStep.new()
	var tile_map: Dictionary = {}
	tile_map["background_varA"] = TileId.at_source(1, Vector2i.ZERO)
	tile_map["background_varB"] = TileId.at_source(2, Vector2i.ZERO)
	
	var variants: Array[String] = ["varA", "varB"]
	var result: Array[TileId] = step._build_background_from_map(variants, tile_map)
	
	assert_int(result.size()).is_equal(2)
	assert_int(result[0].source_id).is_equal(1)
	assert_int(result[1].source_id).is_equal(2)


# ── Map IDs with suffix ─────────────────────────────────────────────

func test_map_ids_with_suffix_returns_only_present_ids() -> void:
	var step = TileSetBuildStep.new()
	var tile_map: Dictionary = {}
	tile_map["platform_single_s1"] = TileId.at_source(1, Vector2i.ZERO)
	# platform_single_s2 not in map
	
	var variants: Array[String] = ["s1", "s2"]
	var result: Array[TileId] = step._map_ids_with_suffix(variants, tile_map, "platform", "single")
	
	assert_int(result.size()).is_equal(1)
	assert_int(result[0].source_id).is_equal(1)


# ── Full build against the default theme assets ──────────────────────

func _build_default_theme_context() -> ThemeBuildContext:
	var context := ThemeBuildContext.new()
	context.theme_name = "default"
	context.report = ThemeBuildReport.new()
	ThemeAssetsLoadStep.new().run(context)
	return context


func _collect_tile_ids(pack: TilePack) -> Array[TileId]:
	var result: Array[TileId] = []
	for field in TILE_PACK_FIELDS:
		var ids: Array = pack.get(field)
		result.append_array(ids)
	return result


func _assert_has_collision(tileset: TileSet, tile_id: TileId) -> void:
	var source := tileset.get_source(tile_id.source_id) as TileSetAtlasSource
	assert_object(source).is_not_null()
	var tile_data := source.get_tile_data(tile_id.atlas_coords, 0)
	assert_object(tile_data).is_not_null()
	assert_int(tile_data.get_collision_polygons_count(0)).is_equal(1)


func _assert_has_no_collision(tileset: TileSet, tile_id: TileId) -> void:
	var source := tileset.get_source(tile_id.source_id) as TileSetAtlasSource
	assert_object(source).is_not_null()
	var tile_data := source.get_tile_data(tile_id.atlas_coords, 0)
	assert_object(tile_data).is_not_null()
	assert_int(tile_data.get_collision_polygons_count(0)).is_zero()


func test_output_theme_info_references_generated_tileset_path() -> void:
	var context := _build_default_theme_context()
	assert_bool(context.report.has_fatal()).is_false()

	TileSetBuildStep.new().run(context)

	assert_bool(context.report.has_fatal()).is_false()
	assert_str(context.theme_info.tileset).is_equal(
		"res://resources/themes/default/default_tileset.tres"
	)


func test_platform_and_wall_sources_receive_solid_collision() -> void:
	var context := _build_default_theme_context()

	TileSetBuildStep.new().run(context)

	var platform_ids := _collect_tile_ids(context.theme_info.platforms)
	var wall_ids := _collect_tile_ids(context.theme_info.walls)
	assert_bool(platform_ids.is_empty()).is_false()
	assert_bool(wall_ids.is_empty()).is_false()

	for tile_id in platform_ids:
		_assert_has_collision(context.tileset, tile_id)
	for tile_id in wall_ids:
		_assert_has_collision(context.tileset, tile_id)


func test_background_sources_receive_no_collision() -> void:
	var context := _build_default_theme_context()

	TileSetBuildStep.new().run(context)

	assert_bool(context.theme_info.background.is_empty()).is_false()
	for tile_id in context.theme_info.background:
		_assert_has_no_collision(context.tileset, tile_id)


# ── Tile size resolution ────────────────────────────────────────────

func test_default_build_uses_world_settings_tile_size() -> void:
	var context := _build_default_theme_context()
	assert_bool(context.report.has_fatal()).is_false()

	TileSetBuildStep.new().run(context)

	assert_bool(context.report.has_fatal()).is_false()
	assert_object(context.tileset).is_not_null()
	assert_vector(context.tileset.tile_size).is_equal(
		Vector2i(World.settings.tile_size, World.settings.tile_size)
	)


func test_context_tile_size_override_is_honored() -> void:
	# The override must stay distinguishable from the configured default,
	# otherwise this case can no longer prove the override is read.
	assert_int(OVERRIDE_TILE_SIZE).is_not_equal(World.settings.tile_size)

	var context := _build_default_theme_context()
	context.tile_size = OVERRIDE_TILE_SIZE
	assert_bool(context.report.has_fatal()).is_false()

	TileSetBuildStep.new().run(context)

	assert_bool(context.report.has_fatal()).is_false()
	assert_object(context.tileset).is_not_null()
	assert_vector(context.tileset.tile_size).is_equal(
		Vector2i(OVERRIDE_TILE_SIZE, OVERRIDE_TILE_SIZE)
	)

	# The resolved size must reach the atlas sources and collision polygons,
	# not only TileSet.tile_size.
	var first_source := context.tileset.get_source(0) as TileSetAtlasSource
	assert_object(first_source).is_not_null()
	assert_vector(first_source.texture_region_size).is_equal(
		Vector2i(OVERRIDE_TILE_SIZE, OVERRIDE_TILE_SIZE)
	)

	var platform_ids := _collect_tile_ids(context.theme_info.platforms)
	assert_bool(platform_ids.is_empty()).is_false()
	var platform_id := platform_ids[0]
	var platform_source := context.tileset.get_source(platform_id.source_id) as TileSetAtlasSource
	assert_object(platform_source).is_not_null()
	var tile_data := platform_source.get_tile_data(platform_id.atlas_coords, 0)
	assert_object(tile_data).is_not_null()
	var half := OVERRIDE_TILE_SIZE / 2.0
	assert_vector(tile_data.get_collision_polygon_points(0, 0)[0]).is_equal(
		Vector2(-half, -half)
	)


# ── Texture loading and tile map build error paths ──────────────────

func _make_assets_with_single_platform() -> ThemeTileAssets:
	var assets = ThemeTileAssets.new()
	var platforms := TileAssetsPack.new()
	var single: Array[String] = ["01"]
	platforms.single = single
	assets.platforms = platforms
	var walls := TileAssetsPack.new()
	assets.walls = walls
	var empty_background: Array[String] = []
	assets.background = empty_background
	return assets


func test_build_tile_map_skips_tiles_with_unloadable_textures() -> void:
	var step = TileSetBuildStep.new()
	var assets = _make_assets_with_single_platform()
	var tileset := TileSet.new()
	var report = ThemeBuildReport.new()

	var tile_map := step._build_tile_map(assets, tileset, "res://assets/sprites/themes/nonexistent_theme_xyz/", report)

	assert_int(tile_map.size()).is_zero()
	assert_bool(report.has_fatal()).is_true()


func test_run_returns_context_without_tileset_when_texture_load_fails() -> void:
	var step = TileSetBuildStep.new()
	var context = ThemeBuildContext.new()
	context.theme_name = "test_theme"
	context.report = ThemeBuildReport.new()
	context.theme_tile_assets = _make_assets_with_single_platform()
	# The texture path res://assets/sprites/themes/test_theme/platform_single_01.png does not
	# exist, so _load_texture adds a fatal and _build_tile_map skips the tile; run() must
	# then return early before assigning context.tileset or context.theme_info.

	step.run(context)

	assert_bool(context.report.has_fatal()).is_true()
	assert_object(context.tileset).is_null()
	assert_object(context.theme_info).is_null()


func test_get_array_by_name_returns_empty_for_unknown_field() -> void:
	var step = TileSetBuildStep.new()
	var pack = TileAssetsPack.new()

	var result: Array[String] = step._get_array_by_name(pack, "not_a_field")

	assert_array(result).is_empty()


func test_load_texture_returns_null_and_adds_error_for_missing_path() -> void:
	var step = TileSetBuildStep.new()
	var report = ThemeBuildReport.new()

	var texture := step._load_texture("res://assets/sprites/themes/nonexistent_theme_xyz/platform_single_01.png", report)

	assert_object(texture).is_null()
	assert_bool(report.has_fatal()).is_true()


func test_load_texture_returns_texture_for_existing_path() -> void:
	var step = TileSetBuildStep.new()
	var report = ThemeBuildReport.new()

	var texture := step._load_texture("res://assets/sprites/themes/default/platform_single_01.png", report)

	assert_object(texture).is_not_null()
	assert_bool(texture is Texture2D).is_true()
	assert_bool(report.has_fatal()).is_false()


func test_add_solid_collision_returns_early_when_tile_data_is_null() -> void:
	var step = TileSetBuildStep.new()
	var source := TileSetAtlasSource.new()

	step._add_solid_collision(source, Vector2i.ZERO)

	var tile_data := source.get_tile_data(Vector2i.ZERO, 0)
	assert_object(tile_data).is_null()


func test_run_returns_same_context_when_theme_tile_assets_missing() -> void:
	var step = TileSetBuildStep.new()
	var context = ThemeBuildContext.new()
	context.theme_name = "test_theme"
	context.report = ThemeBuildReport.new()

	var returned = step.run(context)

	assert_object(returned).is_equal(context)
	assert_bool(context.report.has_fatal()).is_true()
	assert_object(context.tileset).is_null()


func test_build_tile_map_reports_fatal_when_add_source_fails() -> void:
	var report = ThemeBuildReport.new()

	var tile_map := StepWithNullSource.new()._build_tile_map(
		_make_assets_with_single_platform(),
		TileSet.new(),
		"res://assets/sprites/themes/default/",
		report
	)

	assert_int(tile_map.size()).is_zero()
	assert_bool(report.has_fatal()).is_true()
	var messages: Array[String] = []
	for issues in report.get_all_issues().values():
		for issue in issues:
			messages.append((issue as ThemeBuildIssue).message)
	assert_bool(messages.has("Failed to add tile source for: platform_single_01")).is_true()

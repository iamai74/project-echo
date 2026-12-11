## EnemyChaseState unit tests.
## Covers: _get_attack_range default branches (missing weapon, missing
## weapon_data, missing attack) and real-range computation.
extends GdUnitTestSuite


const Fixture = preload("res://test/fixtures/actor_state_fixture.gd")


var enemy


func before_test() -> void:
	enemy = auto_free(Fixture.build_enemy())
	Fixture.add_enemy_states(enemy)
	Fixture.start_enemy(enemy)


func _chase_state() -> EnemyChaseState:
	return enemy.state_machine.states["Chase"] as EnemyChaseState


func test_get_attack_range_defaults_to_60_without_weapon_component() -> void:
	enemy.weapon_component = null

	assert_float(_chase_state()._get_attack_range()).is_equal(60.0)


func test_get_attack_range_defaults_to_60_without_weapon_data() -> void:
	var weapon = mock(WeaponComponent)
	enemy.weapon_component = weapon

	assert_float(_chase_state()._get_attack_range()).is_equal(60.0)


func test_get_attack_range_defaults_to_60_without_attack() -> void:
	var weapon = mock(WeaponComponent)
	var weapon_data := WeaponData.new()
	weapon_data.attacks = []
	weapon_data.initialize()
	weapon.weapon_data = weapon_data
	enemy.weapon_component = weapon

	assert_float(_chase_state()._get_attack_range()).is_equal(60.0)


func test_get_attack_range_uses_attack_hitbox() -> void:
	var weapon = mock(WeaponComponent)
	var attack := AttackDefinition.new()
	attack.attack_type = AttackType.Type.LIGHT
	attack.hitbox_offset = Vector2(-32.0, 0.0)
	attack.hitbox_size = Vector2(64.0, 24.0)
	var weapon_data := WeaponData.new()
	weapon_data.attacks = [attack]
	weapon_data.initialize()
	weapon.weapon_data = weapon_data
	enemy.weapon_component = weapon

	assert_float(_chase_state()._get_attack_range()).is_equal(64.0)

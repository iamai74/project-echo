## EnemyPatrolState unit tests.
## Covers: fall transition when not grounded and negative-offset direction reset.
extends GdUnitTestSuite


const Fixture = preload("res://test/fixtures/actor_state_fixture.gd")


var enemy


func before_test() -> void:
	enemy = auto_free(Fixture.build_enemy())
	Fixture.add_enemy_states(enemy)
	Fixture.start_enemy(enemy, "Patrol")


func _state(state_name: String) -> EnemyState:
	return enemy.state_machine.states[state_name] as EnemyState


func test_not_grounded_transitions_to_fall() -> void:
	enemy.grounded = false

	_state("Patrol").physics_update_state(0.0)

	assert_str(enemy.state_machine.current_state.name).is_equal("Fall")


func test_negative_offset_resets_direction_to_positive() -> void:
	enemy.grounded = true
	enemy.on_wall = false
	enemy.facing_direction.x = -1.0

	var patrol_state := _state("Patrol") as EnemyPatrolState
	patrol_state.enter()
	enemy.global_position.x = -90.0

	patrol_state.physics_update_state(0.0)

	assert_float(patrol_state._direction).is_equal(1.0)
	assert_float(enemy.facing_direction.x).is_equal(1.0)

## EnemyAttackState unit tests.
## Covers: on_attack_finished grounded + movement input -> Move transition.
extends GdUnitTestSuite


class AttackStateWithMovementInput:
	extends EnemyAttackState


	func has_movement_input() -> bool:
		return true


const Fixture = preload("res://test/fixtures/actor_state_fixture.gd")


var enemy


func before_test() -> void:
	enemy = auto_free(Fixture.build_enemy())
	Fixture.add_enemy_states(enemy)
	Fixture.start_enemy(enemy)

	# The production EnemyAttackState inherits EnemyState.has_movement_input(),
	# which is hard-coded to false, so the "Move" branch of on_attack_finished
	# is unreachable with the default state. Register a subclass that reports
	# movement input so that branch can be exercised without touching production code.
	var old_attack: EnemyState = enemy.state_machine.states["Attack"]
	old_attack.free()
	var attack := AttackStateWithMovementInput.new()
	attack.name = "Attack"
	enemy.state_machine.add_child(attack)
	enemy.state_machine.states["Attack"] = attack
	attack.actor = enemy
	attack.state_machine = enemy.state_machine
	attack.setup()


func _state(state_name: String) -> EnemyState:
	return enemy.state_machine.states[state_name] as EnemyState


func test_attack_finishes_into_move_when_grounded_and_movement_input() -> void:
	enemy.grounded = true
	enemy.state_machine.change_state("Attack")
	var attack_state := _state("Attack")

	attack_state.on_attack_finished(AttackDefinition.new())

	assert_str(enemy.state_machine.current_state.name).is_equal("Move")

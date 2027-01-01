class_name VoyageRecorder
extends TripRecorder
## Adds up the figures of the journey to the chalet, over as many drives, days and cars as it takes, beside the logbook that files each drive.


func _physics_process(delta: float) -> void:
	if _world.voyage.driving():
		super(delta)
	else:
		_speed = 0.0
		_height = INF


## The family changes cars: the journey goes on.
func _note_other_car() -> void:
	trip.car = player.car.spec.key


func _note_blow(blow: Blow) -> void:
	if _world.voyage.driving():
		super(blow)


func _note_expense(amount: float) -> void:
	if _world.voyage.driving():
		super(amount)

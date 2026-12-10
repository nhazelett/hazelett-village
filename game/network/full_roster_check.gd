extends Node
## Opt-in headless acceptance mode for the shipped executable. A release
## template starts the normal scene and accepts game arguments after "--".
var frames := 0
var first_frame := -1
var deadline := Time.get_ticks_msec()+90000
var closing := false
var host := false
var measured := false

func _ready() -> void:
	host = SessionLog.arguments.instance == 1
	SessionLog.sink.write_line("INFO","Full roster check waiting for eight players, frames=%d"%frames)
	if host:
		NetTransport.host_cost_sampled.connect(_measured)
	else:
		NetTransport.host_closed.connect(_closed)

func _measured(sent_bytes: int) -> void:
	measured = measured or sent_bytes>0

func _closed(message: String) -> void:
	get_tree().quit(0 if first_frame >= 0 and message=="Host closed the world." else 1)

func _process(_delta: float) -> void:
	if closing:
		return
	if Time.get_ticks_msec() >= deadline:
		SessionLog.sink.write_line("ERROR","Full roster check timed out")
		get_tree().quit(1)
		return
	if NetTransport._bodies.size()!=8:
		if host and first_frame>=0:
			SessionLog.sink.write_line("ERROR","A player left during the full roster check")
			get_tree().quit(1)
		return
	if first_frame<0:
		first_frame = Engine.get_process_frames()
	if not host or Engine.get_process_frames()-first_frame<frames:
		return
	if measured:
		closing = true
		SessionLog.sink.write_line("INFO","Full roster check passed after %d frames"%(Engine.get_process_frames()-first_frame))
		await NetTransport.announce_close()
		NetTransport.leave()
		get_tree().quit()

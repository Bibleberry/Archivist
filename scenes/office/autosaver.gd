class_name Autosaver
extends Node
## Writes the session to its SaveStore after durable changes.
##
## `request_save()` is called for every durable change (GameSession.changed): a page
## viewed, a page collected, a book dropped after a drag (never during it), an
## inquiry resolved... Requests made in the same frame are coalesced into one write
## at the end of the frame, so the save on disk is at most a frame behind. Lifecycle
## events (window close, app pause, focus loss, Android back) flush anything still
## pending, but saving never depends on them: mobile systems may end the process
## without any callback.

## A lifecycle event is about to flush: anything holding back a durable change (an
## inspection frame waiting for its pause) records it now.
signal flushing
signal save_failed(error: Error)
signal save_succeeded

var store: SaveStore
var session: GameSession
## Off for session-only play (overrides, --no-save, or while a recovery choice is pending).
var enabled := false
var last_error: Error = OK
## Completed write attempts, for tests and diagnostics.
var write_count := 0
var _pending := false
var _scheduled := false


func request_save() -> void:
	if not enabled:
		return
	_pending = true
	if not _scheduled:
		_scheduled = true
		_flush_deferred.call_deferred()


func is_pending() -> bool:
	return _pending


## Writes now if a save is pending. Returns the write's result, or OK if none was due.
func flush() -> Error:
	return save_now() if _pending else OK


func save_now() -> Error:
	_pending = false
	if not enabled or store == null or session == null:
		return OK
	last_error = store.write(SaveCodec.encode(session))
	write_count += 1
	if last_error == OK:
		save_succeeded.emit()
	else:
		push_error("Could not save to %s: %s" % [store.primary_path, error_string(last_error)])
		save_failed.emit(last_error)
	return last_error


func _flush_deferred() -> void:
	_scheduled = false
	flush()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_WM_GO_BACK_REQUEST, \
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_EXIT_TREE:
			flushing.emit()
			flush()

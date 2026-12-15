extends RefCounted
## Monotonic autosave scheduling: one authority for "when is the next autosave
## due", independent of frame rate, input volume and idle-timer jitter.
##
## The editor asks due(now_ms) from its housekeeping pass and feeds the result
## of a real publication back here. Time only moves forward and comes from the
## monotonic millisecond clock, so a delayed wake fires immediately instead of
## losing elapsed seconds and a fast display cannot accumulate seconds per
## frame (the NS21 F86-01 defect: 180 frames used to imply 180 seconds).
##
## A failed publication is NOT a checkpoint. note_failed() schedules a bounded
## retry (1 s doubling to 30 s) while the previous good recovery slot the store
## kept stays the newest copy; note_published() starts the next full interval
## from NOW, never from the missed due time, so a long stall cannot trigger a
## burst of catch-up publications.

const DEFAULT_INTERVAL_MS := 180000
const DEFAULT_RETRY_MS := 1000
const MAX_RETRY_MS := 30000

var interval_ms: int = DEFAULT_INTERVAL_MS
var retry_ms: int = DEFAULT_RETRY_MS
var max_retry_ms: int = MAX_RETRY_MS

var _due_ms: int = 0
var _failed_attempts: int = 0


## Start (or restart) the cadence from a known monotonic instant. A manual save
## and a freshly opened document both call this: the schedule describes the
## current dirty state, not the previous document.
func reset(now_ms: int) -> void:
	_due_ms = now_ms + interval_ms
	_failed_attempts = 0


func due(now_ms: int) -> bool:
	return now_ms >= _due_ms


## A schedule that is satisfied: a publication succeeded, or there was nothing
## to publish because the document is clean. The next attempt is one full
## interval away from now.
func note_published(now_ms: int) -> void:
	_failed_attempts = 0
	_due_ms = now_ms + interval_ms


## A publication failed. Retry on a bounded backoff; the due time stays in the
## past until the retry instant, so the gesture-deferral path (which never
## calls this) keeps its immediate retry after commit.
func note_failed(now_ms: int) -> void:
	_failed_attempts += 1
	var delay := retry_ms
	var doublings := mini(_failed_attempts - 1, 8)
	for _i in doublings:
		delay *= 2
		if delay >= max_retry_ms:
			delay = max_retry_ms
			break
	_due_ms = now_ms + delay


func next_due_ms() -> int:
	return _due_ms


func failed_attempts() -> int:
	return _failed_attempts

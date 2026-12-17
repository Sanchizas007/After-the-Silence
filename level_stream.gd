extends Node

# Every location can be the first one mounted after a cold start from a save.
# The shared snow and parquet footsteps ship with the player.
const PACKS := {
	"court": ["art/courtyard.png"],
	"shop": ["art/pharmacy.png", "art/nina.png", "sound/step.wav", "sound/knock.wav"],
	"night": ["art/night.png"],
	"tracks": ["art/tracks.png", "art/booth.png", "art/night_tracks.png"],
	"district": ["art/district.png", "art/strangers.png", "sound/hinge.wav"],
	"flat": ["art/flat.png", "art/third_night.png", "sound/radiator.wav"],
	"convoy": ["art/convoy.png", "art/manifest.png"],
	"motel": ["art/motel.png", "art/keeper.png", "art/innkeeper.png", "art/night_motel.png"],
	"landing": ["art/landing.png"],
	"shelter": ["art/shelter.png", "art/night_shelter.png"],
	"cellar": ["art/cellar.png", "art/handover.png", "sound/signal.wav"],
	"galley": ["art/galley.png", "art/scarf.png", "sound/latch.wav"],
	"jetty": ["art/jetty.png", "art/ferry.png", "art/boathouse.png", "sound/winch.wav"],
	"bank": ["art/bank.png", "sound/bell.wav"],
}
var _mounted := {}


func ensure(key: String, overlay: CanvasLayer) -> void:
	if key.is_empty() or not OS.has_feature("web") or _mounted.has(key) or ResourceLoader.exists("res://" + PACKS[key][0]):
		return
	var window := JavaScriptBridge.get_interface("window")
	var digest: String = window.levelHashes[key]
	var path := "user://%s-%s.pck" % [key, digest]
	var url: String = window.levelURL(key)
	while true:
		if not FileAccess.file_exists(path) or FileAccess.get_sha256(path) != digest:
			await _download(url, path, overlay)
		if FileAccess.file_exists(path) and FileAccess.get_sha256(path) == digest:
			if ProjectSettings.load_resource_pack(path, false):
				_mounted[key] = true
				overlay.load_status("")
				return
		# A timeout, a login page or an incomplete body must never replace
		# a working scene. Keep the transition pending until the retry.
		push_warning("Could not mount %s (%s)" % [key, FileAccess.get_sha256(path) if FileAccess.file_exists(path) else "missing"])
		await overlay.retry_download()


func _download(url: String, path: String, overlay: CanvasLayer) -> void:
	var transfer := HTTPRequest.new()
	transfer.timeout = 35.0
	transfer.download_chunk_size = 1024 * 1024
	transfer.body_size_limit = 16 * 1024 * 1024
	add_child(transfer)
	overlay.load_status("Загрузка…")
	var tick := Timer.new()
	tick.wait_time = 0.2
	transfer.add_child(tick)
	tick.timeout.connect(func():
		var total := transfer.get_body_size()
		var amount := transfer.get_downloaded_bytes()
		if total > 0:
			overlay.load_status(tr("Загрузка   %d %%") % int(100.0 * amount / total))
		elif amount > 0:
			overlay.load_status(tr("Загружено   %d КБ") % int(amount / 1024.0))
	)
	if transfer.request(url) == OK:
		tick.start()
		var result: Array = await transfer.request_completed
		tick.stop()
		if result[0] == HTTPRequest.RESULT_SUCCESS and result[1] == 200:
			var file := FileAccess.open(path, FileAccess.WRITE)
			if file:
				file.store_buffer(result[3])
				file.close()
		else:
			push_warning("Level request failed (transport %s, HTTP %s)" % [result[0],result[1]])
	transfer.queue_free()

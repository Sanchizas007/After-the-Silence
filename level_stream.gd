extends Node

const Voices = preload("res://voice_index.gd")

# Every location can be the first one mounted after a cold start from a save.
# The footsteps, the wind and the bunker's own hum ship with the player; the
# ambience bed of each place travels with its pack, and so does the voice-over
# of the scenes that happen there (see files()).
const PACKS := {
	"court": ["art/courtyard.png", "sound/amb_court.wav"],
	"shop": ["art/pharmacy.png", "art/nina.png", "sound/knock.wav", "sound/amb_shop.wav"],
	"night": ["art/night.png"],
	"tracks": ["art/tracks.png", "art/booth.png", "art/night_tracks.png", "sound/amb_tracks.wav"],
	"district": ["art/district.png", "art/strangers.png", "sound/hinge.wav", "sound/amb_district.wav"],
	"flat": ["art/flat.png", "art/third_night.png", "sound/radiator.wav", "sound/amb_flat.wav"],
	"convoy": ["art/convoy.png", "art/manifest.png", "sound/amb_convoy.wav"],
	"motel": ["art/motel.png", "art/keeper.png", "art/innkeeper.png", "art/night_motel.png", "sound/amb_motel.wav"],
	"landing": ["art/landing.png", "sound/amb_landing.wav"],
	"shelter": ["art/shelter.png", "art/night_shelter.png", "art/stairwell.png", "art/stairs_men.png", "art/seized.png", "art/sleeve.png", "art/mug.png", "sound/amb_shelter.wav"],
	"cellar": ["art/cellar.png", "art/handover.png", "art/waking.png", "sound/signal.wav", "sound/amb_cellar.wav"],
	"galley": ["art/galley.png", "art/scarf.png", "sound/latch.wav", "sound/amb_galley.wav"],
	"jetty": ["art/jetty.png", "art/ferry.png", "art/boathouse.png", "sound/winch.wav", "sound/amb_jetty.wav"],
	"bank": ["art/bank.png", "sound/bell.wav", "sound/amb_bank.wav"],
	"gate": ["art/gate.png", "art/calling.png", "sound/gong.wav", "sound/calling.wav", "sound/amb_gate.wav"],
	"hall": ["art/hall.png", "art/notebook.png", "art/pages.png", "art/order.png", "art/night_hall.png", "sound/amb_hall.wav"],
	"sickroom": ["art/sickroom.png", "sound/amb_sickroom.wav"],
	"ward": ["art/ward.png", "sound/chain.wav", "sound/amb_ward.wav"],
	"yard": ["art/yard.png", "art/departure.png", "sound/amb_yard.wav"],
	"rails": ["art/rails.png", "art/st_walk.png", "art/st_camp.png", "sound/amb_rails.wav"],
	"village": ["art/village.png", "art/st_collapse.png", "sound/amb_village.wav"],
	"platform": ["art/platform.png", "sound/ice_lock.wav", "sound/amb_platform.wav"],
	"duty": ["art/duty.png", "art/st_log.png", "art/st_lastnight.png", "art/st_dawn.png", "art/st_empty.png", "sound/amb_duty.wav"],
	"intro": ["art/intro_hospital.png", "art/intro_kitchen.png", "art/intro_substation.png", "art/intro_evacuation.png", "art/intro_bulletins.png", "art/intro_command.png", "art/intro_hatch.png", "art/intro_street.png", "art/intro_wall.png", "sound/intro_blast.wav", "sound/intro_alarm.wav", "sound/intro_flash.wav", "sound/intro_drone.wav"],
}
var _mounted := {}


# Everything a pack carries: its art and sounds, then the Russian and English
# recording of each line voiced there.
static func files(key: String) -> Array:
	var list: Array = PACKS[key].duplicate()
	for line: String in Voices.BY_PACK.get(key, []):
		for language in ["ru", "en"]:
			list.append("voice/%s/%s.mp3" % [language, line])
	return list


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

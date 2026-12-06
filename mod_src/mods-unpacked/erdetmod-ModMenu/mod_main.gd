extends Node
## erdetmod-ModMenu – modmeny for erdetspill, bygget på Godot Mod Loader.
## Åpnes med MODS-knappen på tittelskjermen, eller F10 hvor som helst.

const MOD_ID := "erdetmod-ModMenu"
const LOG_NAME := "erdetmod-ModMenu"
const VERSJON := "1.1.0"
const GAMEBANANA_SPILL_ID := 26094

var mod_mappe := ""
var spill_mappe := ""
var mods_mappe := ""
## True når noe er endret som krever omstart
var trenger_omstart := false
## zip-filer installert i denne økten (ikke lastet ennå)
var nye_zipper: Array[String] = []

var _meny: CanvasLayer = null
var _forrige_scene: Node = null


func _init() -> void:
	mod_mappe = ModLoaderMod.get_unpacked_dir().path_join(MOD_ID)
	# «Mods»-fane i innstillingene (modmeny, credits, avinstaller)
	ModLoaderMod.install_script_extension(mod_mappe.path_join("extensions/scenes/ui/settings_panel.gd"))


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	spill_mappe = OS.get_executable_path().get_base_dir()
	mods_mappe = spill_mappe.path_join("mods")
	_sjekk_klassecache()
	_sjekk_override()


func _process(_delta: float) -> void:
	var s := get_tree().current_scene
	if s != _forrige_scene:
		_forrige_scene = s
		if s != null and s.scene_file_path == "res://scenes/ui/title_screen.tscn":
			_legg_til_mods_knapp.call_deferred(s)


func _input(event: InputEvent) -> void:
	var tast := event as InputEventKey
	if tast and tast.pressed and not tast.echo and tast.keycode == KEY_F10:
		get_viewport().set_input_as_handled()
		if _meny and is_instance_valid(_meny):
			_meny.lukk()
		else:
			apne_meny()


func apne_meny(fokus_etter: Control = null) -> void:
	if _meny and is_instance_valid(_meny):
		return
	_meny = load(mod_mappe.path_join("meny.gd")).new()
	_meny.hoved = self
	_meny.fokus_etter = fokus_etter
	get_tree().root.add_child(_meny)


func start_paa_nytt() -> void:
	OS.set_restart_on_exit(true, OS.get_cmdline_args())
	get_tree().quit()


## Avinstallerer erdetmod: starter godot/erdetmod.ps1 (lagt der av installeren), som venter
## til spillet er lukket, fjerner erdetmod (også MSI-installeringen) og starter spillet igjen.
## Returnerer en feilmelding, eller "" hvis spillet nå avsluttes.
func avinstaller() -> String:
	if OS.get_name() != "Windows":
		return "Avinstallering fra spillet virker bare på Windows."
	var kilde := spill_mappe.path_join("godot/erdetmod.ps1")
	if not FileAccess.file_exists(kilde):
		return "Fant ikke avinstalleringen. Kjør «Avinstaller erdetmod.bat», eller fjern erdetmod under Innstillinger -> Apper i Windows."
	# kopier ut av spillmappa, siden godot/ blir slettet underveis
	var kopi := OS.get_user_data_dir().path_join("erdetmod_avinstaller.ps1")
	DirAccess.remove_absolute(kopi)
	if DirAccess.copy_absolute(kilde, kopi) != OK:
		return "Kunne ikke klargjøre avinstalleringen."
	var pid := OS.create_process("powershell.exe", [
		"-NoProfile", "-ExecutionPolicy", "Bypass", "-WindowStyle", "Hidden",
		"-File", ProjectSettings.globalize_path(kopi).replace("/", "\\"),
		"-Avinstaller", "-FraSpillet",
		"-Spillmappe", spill_mappe.replace("/", "\\"),
		"-VentPaa", str(OS.get_process_id()),
	])
	if pid <= 0:
		return "Kunne ikke starte avinstalleringen."
	ModLoaderLog.info("Avinstallerer erdetmod – spillet avsluttes.", LOG_NAME)
	get_tree().quit()
	return ""


# ------------------------------------------------------------------ tittelskjerm

func _legg_til_mods_knapp(tittel: Node) -> void:
	if not is_instance_valid(tittel):
		return
	var meny := tittel.get_node_or_null("MenuUI/Meny")
	if meny == null or meny.has_node("ModsButton"):
		return
	var knapp := Button.new()
	knapp.name = "ModsButton"
	knapp.text = "MODS"
	var avslutt = meny.get_node_or_null("ExitButton")
	meny.add_child(knapp)
	if avslutt is Button:
		knapp.custom_minimum_size = avslutt.custom_minimum_size
		knapp.size_flags_horizontal = avslutt.size_flags_horizontal
		knapp.alignment = avslutt.alignment
		# samme utseende som spillets egne menyknapper
		for s in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
			if avslutt.has_theme_stylebox_override(s):
				knapp.add_theme_stylebox_override(s, avslutt.get_theme_stylebox(s))
		for s in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color", "font_outline_color"]:
			if avslutt.has_theme_color_override(s):
				knapp.add_theme_color_override(s, avslutt.get_theme_color(s))
		if avslutt.has_theme_font_size_override("font_size"):
			knapp.add_theme_font_size_override("font_size", avslutt.get_theme_font_size("font_size"))
		if avslutt.has_theme_font_override("font"):
			knapp.add_theme_font_override("font", avslutt.get_theme_font("font"))
		if avslutt.has_theme_constant_override("outline_size"):
			knapp.add_theme_constant_override("outline_size", avslutt.get_theme_constant("outline_size"))
		meny.move_child(knapp, avslutt.get_index())
	knapp.pressed.connect(func(): apne_meny(knapp))


# ------------------------------------------------------------------ vedlikehold

## erdetmod bruker override.cfg, som gjør at Godot leser klasselisten fra <spillmappa>/godot/.
## Når spillet oppdateres kan den bli utdatert – da lager vi den på nytt fra spillets egen.
func _sjekk_klassecache() -> void:
	var spill := ConfigFile.new()
	var ml := ConfigFile.new()
	if spill.load("res://.godot/global_script_class_cache.cfg") != OK:
		return
	if ml.load("res://addons/mod_loader/setup/global_script_class_cache_mod_loader.cfg") != OK:
		return
	var liste: Array = []
	for k in ml.get_value("", "list", []):
		# Godot 4.6 krever disse feltene, GML sin liste mangler dem
		var kopi: Dictionary = k.duplicate()
		if not kopi.has("is_abstract"):
			kopi["is_abstract"] = false
		if not kopi.has("is_tool"):
			kopi["is_tool"] = false
		liste.append(kopi)
	liste.append_array(spill.get_value("", "list", []))
	var mappe := spill_mappe.path_join("godot")
	var naa := ConfigFile.new()
	naa.load(mappe.path_join("global_script_class_cache.cfg"))
	var endret := _klassenavn(naa.get_value("", "list", [])) != _klassenavn(liste)

	var uid_ny := FileAccess.get_file_as_bytes("res://.godot/uid_cache.bin")
	var uid_naa := FileAccess.get_file_as_bytes(mappe.path_join("uid_cache.bin"))
	if not uid_ny.is_empty() and uid_ny != uid_naa:
		var f := FileAccess.open(mappe.path_join("uid_cache.bin"), FileAccess.WRITE)
		if f:
			f.store_buffer(uid_ny)
			f.close()
			endret = true
	if endret:
		var ny := ConfigFile.new()
		ny.set_value("", "list", liste)
		ny.save(mappe.path_join("global_script_class_cache.cfg"))
		trenger_omstart = true
		ModLoaderLog.warning("Spillet er oppdatert – klasselisten er laget på nytt. Start spillet på nytt.", LOG_NAME)


## override.cfg flytter spillets autoloads bak GML (så mods kan utvide dem).
## Hvis spillet får nye/endrede autoloads i en oppdatering, lages lista på nytt.
func _sjekk_override() -> void:
	var sti := spill_mappe.path_join("override.cfg")
	var tekst := FileAccess.get_file_as_string(sti)
	if tekst.is_empty():
		return
	var autoloads := _les_autoloads()
	if autoloads.is_empty():
		return
	var na: PackedStringArray = []
	var etter: PackedStringArray = []
	for a in autoloads:
		na.append("%s=null" % a[0])
		etter.append('%s="%s"' % [a[0], a[1]])
	var ml_store := 'ModLoaderStore="*res://addons/mod_loader/mod_loader_store.gd"'
	var ml := 'ModLoader="*res://addons/mod_loader/mod_loader.gd"'
	var forventet := "\n".join(na) + "\n" + ml_store + "\n" + ml + "\n" + "\n".join(etter)
	var i := tekst.find("[autoload]")
	if i < 0:
		return
	var naa := tekst.substr(i + "[autoload]".length()).strip_edges()
	if naa.replace("\r", "") == forventet:
		return
	var ny := tekst.substr(0, i) + "[autoload]\n\n" + forventet + "\n"
	var f := FileAccess.open(sti, FileAccess.WRITE)
	if f:
		f.store_string(ny)
		f.close()
		trenger_omstart = true
		ModLoaderLog.warning("Spillets autoloads er endret – override.cfg er oppdatert. Start spillet på nytt.", LOG_NAME)


## Leser autoload-lista ([navn, verdi]) fra spillets project.binary.
func _les_autoloads() -> Array:
	var ut := []
	var f := FileAccess.open("res://project.binary", FileAccess.READ)
	if f == null or f.get_buffer(4).get_string_from_ascii() != "ECFG":
		return ut
	var antall := f.get_32()
	for i in antall:
		var nokkel := f.get_buffer(f.get_32()).get_string_from_utf8()
		var verdi := f.get_buffer(f.get_32())
		if nokkel.begins_with("autoload/"):
			var v = bytes_to_var(verdi)
			if v is String:
				ut.append([nokkel.substr(9), v])
	return ut


func _klassenavn(liste: Array) -> Array:
	var ut := []
	for k in liste:
		ut.append("%s|%s" % [k.get("class", ""), k.get("path", "")])
	ut.sort()
	return ut

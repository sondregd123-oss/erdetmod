extends CanvasLayer
## erdetmod – modmeny (F10 eller «MODS» på tittelskjermen).

const GB_SIDE := "https://gamebanana.com"
const GB_SPOR := "user://erdetmod_gamebanana.cfg"

var hoved: Node            # mod_main.gd
var fokus_etter: Control

var gb: Node
var _faner: TabContainer
var _mine_liste: VBoxContainer
var _omstart_rad: HBoxContainer
var _status: Label
var _spor := ConfigFile.new()     # zip-filnavn -> GameBanana mod_id / fil_id
var _oppdateringer: Dictionary = {}  # zip-filnavn -> GameBanana mod_id

# GameBanana-fanen
var _gb_innhold: VBoxContainer
var _sok_felt: LineEdit
var _sortering: OptionButton
var _gb_liste: GridContainer
var _gb_scroll: ScrollContainer
var _side_label: Label
var _forrige_knapp: Button
var _neste_knapp: Button
var _detaljer: VBoxContainer
var _side := 1
var _sok_tekst := ""
var _laster := false
var _foresporsel := 0

var _var_pauset := false
var _forrige_mus := Input.MOUSE_MODE_VISIBLE


func _ready() -> void:
	layer = 250   # over spillets egne lag (advarselen bruker 200)
	process_mode = Node.PROCESS_MODE_ALWAYS
	_spor.load(GB_SPOR)
	gb = load(hoved.mod_mappe.path_join("gamebanana.gd")).new()
	add_child(gb)
	_var_pauset = get_tree().paused
	get_tree().paused = true
	_forrige_mus = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_bygg()
	_fyll_mine_mods()


func lukk() -> void:
	get_tree().paused = _var_pauset
	Input.mouse_mode = _forrige_mus
	if fokus_etter and is_instance_valid(fokus_etter):
		fokus_etter.grab_focus.call_deferred()
	queue_free()


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if _detaljer.visible:
			_vis_liste()
		else:
			lukk()


func _unhandled_input(event: InputEvent) -> void:
	# Ikke la tastetrykk lekke gjennom til spillet bak menyen
	if event is InputEventKey or event is InputEventJoypadButton or event is InputEventMouseButton:
		get_viewport().set_input_as_handled()


# ================================================================== bygging

func _bygg() -> void:
	var bakgrunn := ColorRect.new()
	bakgrunn.color = Color(0, 0, 0, 0.8)
	bakgrunn.set_anchors_preset(Control.PRESET_FULL_RECT)
	bakgrunn.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(bakgrunn)

	var marg := MarginContainer.new()
	marg.set_anchors_preset(Control.PRESET_FULL_RECT)
	for s in ["left", "right", "top", "bottom"]:
		marg.add_theme_constant_override("margin_" + s, 16)
	bakgrunn.add_child(marg)

	var panel := PanelContainer.new()
	marg.add_child(panel)
	var innhold := VBoxContainer.new()
	innhold.add_theme_constant_override("separation", 6)
	panel.add_child(innhold)

	var topp := HBoxContainer.new()
	innhold.add_child(topp)
	var tittel := Label.new()
	tittel.text = "MODS  (erdetmod %s · Godot Mod Loader %s)" % [hoved.VERSJON, ModLoaderStore.MODLOADER_VERSION]
	tittel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tittel.clip_text = true
	topp.add_child(tittel)
	var lukk_knapp := Button.new()
	lukk_knapp.text = "Lukk (Esc)"
	lukk_knapp.pressed.connect(lukk)
	topp.add_child(lukk_knapp)

	_faner = TabContainer.new()
	_faner.size_flags_vertical = Control.SIZE_EXPAND_FILL
	innhold.add_child(_faner)
	_faner.add_child(_bygg_mine_mods())
	_faner.add_child(_bygg_gamebanana())
	_faner.tab_changed.connect(_fane_byttet)

	_omstart_rad = HBoxContainer.new()
	innhold.add_child(_omstart_rad)
	var oml := Label.new()
	oml.text = "Endringene trer i kraft når spillet startes på nytt."
	oml.add_theme_color_override("font_color", Color(1, 0.85, 0.3))
	oml.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	oml.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_omstart_rad.add_child(oml)
	var omk := Button.new()
	omk.text = "Start på nytt"
	omk.pressed.connect(hoved.start_paa_nytt)
	_omstart_rad.add_child(omk)
	_omstart_rad.visible = hoved.trenger_omstart

	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.visible = false
	innhold.add_child(_status)

	lukk_knapp.grab_focus.call_deferred()


func _fane_byttet(i: int) -> void:
	if i == 1 and _gb_liste.get_child_count() == 0:
		_last_side()


func _bygg_mine_mods() -> Control:
	var fane := VBoxContainer.new()
	fane.name = "Mine mods"
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	fane.add_child(scroll)
	_mine_liste = VBoxContainer.new()
	_mine_liste.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mine_liste.add_theme_constant_override("separation", 4)
	scroll.add_child(_mine_liste)

	var knapper := HBoxContainer.new()
	fane.add_child(knapper)
	var mappe := Button.new()
	mappe.text = "Åpne mods-mappa"
	mappe.pressed.connect(func(): OS.shell_open(hoved.mods_mappe))
	knapper.add_child(mappe)
	var sjekk := Button.new()
	sjekk.text = "Se etter oppdateringer"
	sjekk.pressed.connect(_sjekk_oppdateringer)
	knapper.add_child(sjekk)
	return fane


func _bygg_gamebanana() -> Control:
	var fane := VBoxContainer.new()
	fane.name = "GameBanana"
	_gb_innhold = VBoxContainer.new()
	_gb_innhold.size_flags_vertical = Control.SIZE_EXPAND_FILL
	fane.add_child(_gb_innhold)

	var sokrad := HBoxContainer.new()
	_gb_innhold.add_child(sokrad)
	_sok_felt = LineEdit.new()
	_sok_felt.placeholder_text = "Søk etter mods..."
	_sok_felt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sok_felt.text_submitted.connect(func(_t): _start_sok())
	sokrad.add_child(_sok_felt)
	var sokk := Button.new()
	sokk.text = "Søk"
	sokk.pressed.connect(_start_sok)
	sokrad.add_child(sokk)
	_sortering = OptionButton.new()
	for navn in gb.SORTERING:
		_sortering.add_item(navn)
	_sortering.item_selected.connect(_sortering_valgt)
	sokrad.add_child(_sortering)

	_gb_scroll = ScrollContainer.new()
	_gb_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_gb_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_gb_innhold.add_child(_gb_scroll)
	_gb_liste = GridContainer.new()
	_gb_liste.columns = 3
	_gb_liste.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_gb_liste.add_theme_constant_override("h_separation", 6)
	_gb_liste.add_theme_constant_override("v_separation", 6)
	_gb_scroll.add_child(_gb_liste)

	var sider := HBoxContainer.new()
	sider.alignment = BoxContainer.ALIGNMENT_CENTER
	_gb_innhold.add_child(sider)
	_forrige_knapp = Button.new()
	_forrige_knapp.text = "< Forrige"
	_forrige_knapp.pressed.connect(_bla.bind(-1))
	sider.add_child(_forrige_knapp)
	_side_label = Label.new()
	sider.add_child(_side_label)
	_neste_knapp = Button.new()
	_neste_knapp.text = "Neste >"
	_neste_knapp.pressed.connect(_bla.bind(1))
	sider.add_child(_neste_knapp)

	var adv := Label.new()
	adv.text = "Mods kan kjøre kode på PC-en din. Installer bare mods du stoler på."
	adv.add_theme_color_override("font_color", Color(1, 0.6, 0.5))
	adv.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_gb_innhold.add_child(adv)

	_detaljer = VBoxContainer.new()
	_detaljer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_detaljer.visible = false
	fane.add_child(_detaljer)
	return fane


# ================================================================== Mine mods

## Samler alle mods: de GML har lastet, pluss zip-er i mods-mappa som ikke er lastet ennå.
func _alle_mods() -> Array:
	var ut := []
	var kjente_zipper := {}
	var alle: Dictionary = ModLoaderMod.get_mod_data_all()
	for id in alle:
		var md: ModData = alle[id]
		var man: ModManifest = md.manifest
		var feil := "\n".join(md.load_errors) if md.load_errors.size() > 0 else ""
		if man and man.validation_messages_error.size() > 0:
			feil = "\n".join(man.validation_messages_error)
		ut.append({
			"id": str(id),
			"navn": man.name if man and man.name != "" else str(id),
			"versjon": man.version_number if man else "?",
			"forfatter": ", ".join(man.authors) if man and man.authors.size() > 0 else (man.mod_namespace if man else "?"),
			"beskrivelse": man.description if man else "",
			"aktiv": md.is_active,
			"laast": md.is_locked or str(id) == hoved.MOD_ID,
			"feil": feil,
			"zip": md.zip_path,
			"ny": false,
		})
		if md.zip_path != "":
			kjente_zipper[md.zip_path.get_file()] = true
	var d := DirAccess.open(hoved.mods_mappe)
	if d:
		for f in d.get_files():
			if f.get_extension().to_lower() == "zip" and not kjente_zipper.has(f):
				ut.append({"id": f.get_basename(), "navn": f.get_basename(), "versjon": "", "forfatter": "",
					"beskrivelse": "", "aktiv": true, "laast": false, "feil": "", "ny": true,
					"zip": hoved.mods_mappe.path_join(f)})
	ut.sort_custom(func(a, b): return a.navn.naturalnocasecmp_to(b.navn) < 0)
	return ut


func _fyll_mine_mods() -> void:
	for c in _mine_liste.get_children():
		c.queue_free()
	var mods := _alle_mods()
	if mods.size() <= 1:
		var l := Label.new()
		l.text = "Ingen andre mods installert ennå.\nHent mods fra GameBanana-fanen, eller legg .zip-filer i mods-mappa."
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_mine_liste.add_child(l)
	for m in mods:
		_mine_liste.add_child(_mod_rad(m))
	_omstart_rad.visible = hoved.trenger_omstart


func _mod_rad(m: Dictionary) -> Control:
	var boks := PanelContainer.new()
	var rad := HBoxContainer.new()
	boks.add_child(rad)
	var av := Button.new()
	av.toggle_mode = true
	av.custom_minimum_size = Vector2(44, 0)
	av.button_pressed = m.aktiv
	av.disabled = m.laast or m.ny
	av.tooltip_text = "Alltid på" if m.laast else "Slå moden av/på"
	_vis_av_paa(av, m.aktiv)
	av.toggled.connect(_sett_aktiv.bind(m.id, av))
	rad.add_child(av)
	var tekst := VBoxContainer.new()
	tekst.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rad.add_child(tekst)
	var navn := Label.new()
	navn.text = m.navn
	if m.versjon != "":
		navn.text += "  v" + m.versjon
	if m.forfatter != "":
		navn.text += "  –  " + m.forfatter
	navn.clip_text = true
	navn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	tekst.add_child(navn)
	var info := Label.new()
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_theme_font_size_override("font_size", 10)
	if m.feil != "":
		info.text = "Feil: " + m.feil
		info.add_theme_color_override("font_color", Color(1, 0.45, 0.4))
	elif m.ny:
		info.text = "Ny – lastes når spillet startes på nytt"
		info.add_theme_color_override("font_color", Color(1, 0.85, 0.3))
	else:
		info.text = m.beskrivelse
		info.modulate.a = 0.75
	if info.text != "":
		tekst.add_child(info)
	var zip_navn: String = m.zip.get_file()
	if _oppdateringer.has(zip_navn):
		var oppd := Button.new()
		oppd.text = "Oppdater"
		oppd.pressed.connect(_installer.bind(int(_oppdateringer[zip_navn]), m.navn))
		rad.add_child(oppd)
	if _spor.has_section(zip_navn):
		var side := Button.new()
		side.text = "GB"
		side.tooltip_text = "Åpne på GameBanana"
		side.pressed.connect(OS.shell_open.bind("%s/mods/%d" % [GB_SIDE, int(_spor.get_value(zip_navn, "mod_id", 0))]))
		rad.add_child(side)
	if not m.laast and m.zip != "":
		var slett := Button.new()
		slett.text = "Slett"
		slett.pressed.connect(_bekreft.bind("Slette «%s»?" % m.navn, _slett.bind(m.zip)))
		rad.add_child(slett)
	return boks


func _vis_av_paa(knapp: Button, paa: bool) -> void:
	knapp.text = "PÅ" if paa else "AV"
	var farge := Color(0.45, 0.95, 0.45) if paa else Color(0.75, 0.75, 0.75)
	for s in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color", "font_disabled_color"]:
		knapp.add_theme_color_override(s, farge if s != "font_disabled_color" else farge.darkened(0.3))


func _sett_aktiv(paa: bool, id: String, knapp: Button) -> void:
	_vis_av_paa(knapp, paa)
	if paa:
		ModLoaderUserProfile.enable_mod(id)
	else:
		ModLoaderUserProfile.disable_mod(id)
	hoved.trenger_omstart = true
	_omstart_rad.visible = true


func _slett(zip: String) -> void:
	DirAccess.remove_absolute(zip)
	if _spor.has_section(zip.get_file()):
		_spor.erase_section(zip.get_file())
		_spor.save(GB_SPOR)
	hoved.trenger_omstart = true
	_fyll_mine_mods()


func _sjekk_oppdateringer() -> void:
	_oppdateringer.clear()
	var antall := 0
	_vis_status("Ser etter oppdateringer...")
	for zip_navn in _spor.get_sections():
		if not FileAccess.file_exists(hoved.mods_mappe.path_join(zip_navn)):
			continue
		antall += 1
		var mod_id := int(_spor.get_value(zip_navn, "mod_id", 0))
		var f: Dictionary = gb.nyeste_fil(await gb.mod_filer(mod_id))
		if not f.is_empty() and int(f._idRow) != int(_spor.get_value(zip_navn, "fil_id", 0)):
			_oppdateringer[zip_navn] = mod_id
	if not is_inside_tree():
		return
	_fyll_mine_mods()
	if antall == 0:
		_vis_status("Ingen av modsene dine er installert fra GameBanana via denne menyen.")
	elif _oppdateringer.is_empty():
		_vis_status("Alle modsene er oppdatert.")
	else:
		_vis_status("%d oppdatering(er) funnet." % _oppdateringer.size())


# ================================================================== GameBanana

func _start_sok() -> void:
	_sok_tekst = _sok_felt.text.strip_edges()
	_side = 1
	_last_side()


func _sortering_valgt(_i: int) -> void:
	_sok_felt.text = ""
	_sok_tekst = ""
	_side = 1
	_last_side()


func _bla(retning: int) -> void:
	_side = max(1, _side + retning)
	_last_side()


func _last_side() -> void:
	_foresporsel += 1
	var min_foresporsel := _foresporsel
	_vis_liste()
	for c in _gb_liste.get_children():
		c.queue_free()
	_side_label.text = "Laster..."
	_forrige_knapp.disabled = true
	_neste_knapp.disabled = true
	var data
	if _sok_tekst != "":
		data = await gb.sok(hoved.GAMEBANANA_SPILL_ID, _sok_tekst, _side)
	else:
		var sort: String = gb.SORTERING.values()[_sortering.selected]
		data = await gb.liste_mods(hoved.GAMEBANANA_SPILL_ID, _side, sort)
	if not is_inside_tree() or min_foresporsel != _foresporsel:
		return
	if typeof(data) != TYPE_DICTIONARY or not data.has("_aRecords"):
		_side_label.text = "Fikk ikke kontakt med GameBanana"
		_forrige_knapp.disabled = _side <= 1
		return
	var poster: Array = data._aRecords
	var meta: Dictionary = data.get("_aMetadata", {})
	var totalt := int(meta.get("_nRecordCount", poster.size()))
	var per_side: int = max(1, int(meta.get("_nPerpage", 12)))
	var sider: int = max(1, ceili(float(totalt) / per_side))
	_side_label.text = "  Side %d av %d  (%d mods)  " % [_side, sider, totalt]
	_forrige_knapp.disabled = _side <= 1
	_neste_knapp.disabled = bool(meta.get("_bIsComplete", true)) and _side >= sider
	if poster.is_empty():
		var l := Label.new()
		l.text = "Ingen mods funnet."
		_gb_liste.add_child(l)
	for p in poster:
		if p.get("_sModelName", "Mod") != "Mod":
			continue
		_gb_liste.add_child(_mod_kort(p))
	_gb_scroll.scroll_vertical = 0


func _mod_kort(p: Dictionary) -> Control:
	var kort := Button.new()
	kort.custom_minimum_size = Vector2(0, 120)
	kort.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	kort.clip_contents = true
	kort.pressed.connect(_vis_detaljer.bind(int(p._idRow)))
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 4
	v.offset_top = 4
	v.offset_right = -4
	v.offset_bottom = -4
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	kort.add_child(v)
	var bilde := TextureRect.new()
	bilde.custom_minimum_size = Vector2(0, 70)
	bilde.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bilde.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	bilde.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bilde.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(bilde)
	var navn := Label.new()
	navn.text = str(p.get("_sName", "?"))
	navn.clip_text = true
	navn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	navn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(navn)
	var info := Label.new()
	var forfatter: String = p.get("_aSubmitter", {}).get("_sName", "?")
	info.text = "%s  ♥%d" % [forfatter, int(p.get("_nLikeCount", 0))]
	info.clip_text = true
	info.add_theme_font_size_override("font_size", 10)
	info.modulate.a = 0.7
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(info)
	_sett_bilde(bilde, p, false)
	return kort


func _sett_bilde(rect: TextureRect, p: Dictionary, stor: bool) -> void:
	var tex: Texture2D = await gb.hent_bilde(p, stor)
	if tex and is_instance_valid(rect):
		rect.texture = tex


func _vis_liste() -> void:
	_detaljer.visible = false
	_gb_innhold.visible = true


func _vis_detaljer(mod_id: int) -> void:
	_gb_innhold.visible = false
	_detaljer.visible = true
	for c in _detaljer.get_children():
		c.queue_free()
	var laster := Label.new()
	laster.text = "Laster..."
	_detaljer.add_child(laster)
	var d = await gb.mod_detaljer(mod_id)
	if not is_inside_tree() or not _detaljer.visible:
		return
	laster.queue_free()
	if typeof(d) != TYPE_DICTIONARY:
		var feil := Label.new()
		feil.text = "Fikk ikke hentet moden."
		_detaljer.add_child(feil)
		_detaljer.add_child(_tilbake_knapp())
		return

	var topp := HBoxContainer.new()
	_detaljer.add_child(topp)
	topp.add_child(_tilbake_knapp())
	var navn := Label.new()
	navn.text = str(d.get("_sName", ""))
	navn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	navn.clip_text = true
	navn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	topp.add_child(navn)

	var midt := HBoxContainer.new()
	midt.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_detaljer.add_child(midt)
	var bilde := TextureRect.new()
	bilde.custom_minimum_size = Vector2(200, 150)
	bilde.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bilde.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	bilde.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	midt.add_child(bilde)
	_sett_bilde(bilde, d, true)
	var tekst := RichTextLabel.new()
	tekst.bbcode_enabled = true
	tekst.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tekst.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tekst.add_theme_font_size_override("normal_font_size", 11)
	tekst.add_theme_font_size_override("bold_font_size", 11)
	var sub: Dictionary = d.get("_aSubmitter", {})
	var f: Dictionary = gb.nyeste_fil(d)
	var versjon := str(d.get("_sVersion", ""))
	var hode := "[b]Av:[/b] %s   [b]Versjon:[/b] %s\n[b]Nedlastinger:[/b] %d   [b]Likes:[/b] %d\n" % [
		sub.get("_sName", "?"), versjon if versjon != "" else "?",
		int(d.get("_nDownloadCount", 0)), int(d.get("_nLikeCount", 0))]
	if not f.is_empty():
		hode += "[b]Fil:[/b] %s (%s)\n" % [f.get("_sFile", "?"), String.humanize_size(int(f.get("_nFilesize", 0)))]
	tekst.text = hode + "\n" + gb.html_til_bbcode(str(d.get("_sText", "")))
	midt.add_child(tekst)

	var knapper := HBoxContainer.new()
	_detaljer.add_child(knapper)
	var inst := Button.new()
	var installert := _installert_som(d)
	if installert == "":
		inst.text = "Installer"
	elif not f.is_empty() and installert == f.get("_sFile", ""):
		inst.text = "Installert – installer på nytt"
	else:
		inst.text = "Oppdater"
	inst.disabled = f.is_empty()
	inst.pressed.connect(_installer.bind(mod_id, str(d.get("_sName", ""))))
	knapper.add_child(inst)
	var aapne := Button.new()
	aapne.text = "Åpne på GameBanana"
	aapne.pressed.connect(OS.shell_open.bind(str(d.get("_sProfileUrl", "%s/mods/%d" % [GB_SIDE, mod_id]))))
	knapper.add_child(aapne)
	inst.grab_focus.call_deferred()


## Returnerer zip-filnavnet hvis en av filene til denne GameBanana-moden ligger i mods-mappa.
func _installert_som(d: Dictionary) -> String:
	var mod_id := int(d.get("_idRow", 0))
	for seksjon in _spor.get_sections():
		if int(_spor.get_value(seksjon, "mod_id", 0)) == mod_id and FileAccess.file_exists(hoved.mods_mappe.path_join(seksjon)):
			return seksjon
	var filer = d.get("_aFiles", [])
	if typeof(filer) == TYPE_ARRAY:
		for fil in filer:
			var navn := str(fil.get("_sFile", ""))
			if navn != "" and FileAccess.file_exists(hoved.mods_mappe.path_join(navn)):
				# installert manuelt – husk koblingen
				_spor.set_value(navn, "mod_id", mod_id)
				_spor.set_value(navn, "fil_id", int(fil.get("_idRow", 0)))
				_spor.save(GB_SPOR)
				return navn
	return ""


func _tilbake_knapp() -> Button:
	var b := Button.new()
	b.text = "< Tilbake"
	b.pressed.connect(_vis_liste)
	return b


# ================================================================== installering

func _installer(mod_id: int, navn: String) -> void:
	if _laster:
		return
	_laster = true
	_vis_status("Henter filinfo for «%s»..." % navn)
	var f: Dictionary = gb.nyeste_fil(await gb.mod_filer(mod_id))
	if f.is_empty():
		_ferdig("Fant ingen fil å laste ned.")
		return
	var filnavn: String = f.get("_sFile", "mod.zip").get_file()
	if filnavn.get_extension().to_lower() != "zip":
		_ferdig("«%s» er en .%s-fil. Godot Mod Loader bruker bare .zip – se GameBanana-siden for instruksjoner." % [filnavn, filnavn.get_extension()])
		return
	var tmp: String = hoved.mods_mappe.path_join(filnavn + ".part")
	var ok: bool = await gb.last_ned(str(f._sDownloadUrl), tmp, _vis_fremdrift.bind(filnavn))
	if not is_inside_tree():
		return
	if not ok:
		DirAccess.remove_absolute(tmp)
		_ferdig("Nedlastingen feilet.")
		return
	var mod_id_gml := _sjekk_zip(tmp)
	if mod_id_gml == "":
		DirAccess.remove_absolute(tmp)
		_ferdig("«%s» er ikke en Godot Mod Loader-mod (fant ingen mods-unpacked/<mod>/manifest.json). Se GameBanana-siden for hvordan den installeres." % navn)
		return
	# Fjern eldre versjoner av samme mod
	for m in _alle_mods():
		if m.zip != "" and m.zip.get_file() != filnavn and (m.id == mod_id_gml or _spor_mod_id(m.zip.get_file()) == mod_id):
			DirAccess.remove_absolute(m.zip)
			if _spor.has_section(m.zip.get_file()):
				_spor.erase_section(m.zip.get_file())
	var maal: String = hoved.mods_mappe.path_join(filnavn)
	if FileAccess.file_exists(maal):
		DirAccess.remove_absolute(maal)
	if DirAccess.rename_absolute(tmp, maal) != OK:
		_ferdig("Klarte ikke å lagre %s i mods-mappa." % filnavn)
		return
	_spor.set_value(filnavn, "mod_id", mod_id)
	_spor.set_value(filnavn, "fil_id", int(f._idRow))
	_spor.save(GB_SPOR)
	_oppdateringer.erase(filnavn)
	hoved.trenger_omstart = true
	_fyll_mine_mods()
	_ferdig("«%s» er installert! Start spillet på nytt for å bruke den." % navn)


func _vis_fremdrift(lastet: int, totalt: int, filnavn: String) -> void:
	if totalt > 0:
		_vis_status("Laster ned %s... %d%%" % [filnavn, int(100.0 * lastet / totalt)])
	else:
		_vis_status("Laster ned %s... %s" % [filnavn, String.humanize_size(lastet)])


## Sjekker at zip-en er en GML-mod. Returnerer mod-ID (mappenavnet), eller "".
func _sjekk_zip(sti: String) -> String:
	var zip := ZIPReader.new()
	if zip.open(sti) != OK:
		return ""
	var id := ""
	for fil: String in zip.get_files():
		var deler := fil.split("/")
		if deler.size() == 3 and deler[0] == "mods-unpacked" and deler[2] == "manifest.json":
			id = deler[1]
			break
	zip.close()
	return id


func _spor_mod_id(zip_navn: String) -> int:
	return int(_spor.get_value(zip_navn, "mod_id", -1)) if _spor.has_section(zip_navn) else -1


# ================================================================== småting

func _vis_status(t: String) -> void:
	if is_instance_valid(_status):
		_status.text = t
		_status.visible = t != ""


func _ferdig(t: String) -> void:
	_laster = false
	_vis_status(t)


func _bekreft(sporsmal: String, ja: Callable) -> void:
	var d := ConfirmationDialog.new()
	d.dialog_text = sporsmal
	d.ok_button_text = "Ja"
	d.cancel_button_text = "Avbryt"
	d.process_mode = Node.PROCESS_MODE_ALWAYS
	d.confirmed.connect(ja)
	d.confirmed.connect(d.queue_free)
	d.canceled.connect(d.queue_free)
	add_child(d)
	d.popup_centered()

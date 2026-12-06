extends "res://scenes/ui/settings_panel.gd"
## erdetmod: legger til en «Mods»-fane i innstillingene, med modmenyen,
## credits og «Avinstaller erdetmod».
## NB: ingen autowrap-labels her – i en skjult fane gir de enorm minstehøyde
## (TabContainer.use_hidden_tabs_for_min_size), og da blir hele panelet tomt.

const _ERDETMOD_NODE := "ModLoader/erdetmod-ModMenu"
const _SHADER_REPO := "https://github.com/Simonkamon11/ErdetspillShaderMod"


func _build_settings_panel() -> void:
	var prev_tab := 0
	if _tabs != null and is_instance_valid(_tabs):
		prev_tab = _tabs.current_tab
	super()
	_bygg_erdetmod_fane(_add_tab_page("Mods"))
	_tabs.current_tab = clampi(prev_tab, 0, _tabs.get_tab_count() - 1)


func _erdetmod() -> Node:
	return get_tree().root.get_node_or_null(_ERDETMOD_NODE)


func _erdetmod_label(page: Control, tekst: String, dempet := false) -> void:
	var l := Label.new()
	l.text = tekst
	if dempet:
		l.modulate = Color(1, 1, 1, 0.7)
	page.add_child(l)


func _bygg_erdetmod_fane(page: VBoxContainer) -> void:
	var em := _erdetmod()
	var versjon = "?"
	if em:
		versjon = em.get_script().get_script_constant_map().get("VERSJON", "?")
	var aktive := 0
	for id in ModLoaderMod.get_mod_data_all():
		if ModLoaderMod.is_mod_active(id):
			aktive += 1
	_erdetmod_label(page, "erdetmod %s  -  %d mods aktive" % [versjon, aktive])

	var apne := Button.new()
	apne.text = "Åpne modmenyen (F10)"
	apne.pressed.connect(func():
		var m := _erdetmod()
		if m:
			m.apne_meny(apne)
	)
	page.add_child(apne)

	page.add_child(HSeparator.new())
	_erdetmod_label(page, "Credits:")
	_erdetmod_label(page, "ErdetShader - Monkamon (Simonkamon11) og ManjaFrons")
	_erdetmod_label(page, "Godot Mod Loader - GodotModding-teamet")
	var repo := Button.new()
	repo.text = "ErdetShader på GitHub"
	repo.pressed.connect(func(): OS.shell_open(_SHADER_REPO))
	page.add_child(repo)

	page.add_child(HSeparator.new())
	var avinst := Button.new()
	avinst.text = "Avinstaller erdetmod"
	avinst.add_theme_color_override("font_color", Color(1.0, 0.55, 0.5))
	avinst.pressed.connect(_spor_avinstaller)
	page.add_child(avinst)
	_erdetmod_label(page, "Spillet lukkes og starter på nytt uten mods.", true)
	_erdetmod_label(page, "Modsene i mods-mappa blir liggende.", true)


func _spor_avinstaller() -> void:
	var d := ConfirmationDialog.new()
	d.title = "erdetmod"
	d.dialog_text = "Avinstallere erdetmod?\n\nSpillet lukkes, erdetmod fjernes,\nog erdetspill starter på nytt uten mods."
	d.ok_button_text = "Avinstaller"
	d.cancel_button_text = "Avbryt"
	d.process_mode = Node.PROCESS_MODE_ALWAYS
	d.confirmed.connect(func():
		var em := _erdetmod()
		var feil: String = "erdetmod-ModMenu mangler." if em == null else em.avinstaller()
		if feil != "":
			var a := AcceptDialog.new()
			a.title = "erdetmod"
			a.dialog_text = feil
			a.process_mode = Node.PROCESS_MODE_ALWAYS
			a.confirmed.connect(a.queue_free)
			a.canceled.connect(a.queue_free)
			get_tree().root.add_child(a)
			a.popup_centered()
	)
	d.confirmed.connect(d.queue_free)
	d.canceled.connect(d.queue_free)
	get_tree().root.add_child(d)
	d.popup_centered()

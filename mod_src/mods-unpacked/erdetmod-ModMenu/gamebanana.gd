extends Node
## Liten klient for GameBanana sitt offentlige API (apiv11).

const API := "https://gamebanana.com/apiv11"
const HODER := ["User-Agent: erdetmod/1.0 (erdetspill mod menu)", "Accept: application/json"]

const SORTERING := {
	"Mest lastet ned": "Generic_MostDownloaded",
	"Sist oppdatert": "Generic_LatestUpdated",
	"Nyeste": "Generic_Newest",
	"Mest likt": "Generic_MostLiked",
}

var _bilde_cache: Dictionary = {}


## Henter JSON. Returnerer null ved feil.
func hent_json(url: String) -> Variant:
	var res: Array = await _hent(url)
	if res.is_empty():
		return null
	return JSON.parse_string((res[3] as PackedByteArray).get_string_from_utf8())


func liste_mods(spill_id: int, side: int, sortering: String, per_side := 12) -> Variant:
	return await hent_json("%s/Mod/Index?_nPage=%d&_nPerpage=%d&_aFilters%%5BGeneric_Game%%5D=%d&_sSort=%s" % [API, side, per_side, spill_id, sortering])


func sok(spill_id: int, tekst: String, side: int) -> Variant:
	return await hent_json("%s/Util/Search/Results?_sModelName=Mod&_sOrder=best_match&_idGameRow=%d&_sSearchString=%s&_nPage=%d" % [API, spill_id, tekst.uri_encode(), side])


func mod_detaljer(mod_id: int) -> Variant:
	return await hent_json("%s/Mod/%d/ProfilePage" % [API, mod_id])


func mod_filer(mod_id: int) -> Variant:
	return await hent_json("%s/Mod/%d/DownloadPage" % [API, mod_id])


## Nyeste fil (som ikke er arkivert) fra en DownloadPage/ProfilePage-respons.
static func nyeste_fil(data) -> Dictionary:
	var beste: Dictionary = {}
	if typeof(data) != TYPE_DICTIONARY or not data.has("_aFiles") or data._aFiles == null:
		return beste
	for f in data._aFiles:
		if f.get("_bIsArchived", false):
			continue
		if beste.is_empty() or int(f.get("_tsDateAdded", 0)) > int(beste.get("_tsDateAdded", 0)):
			beste = f
	return beste


## Første forhåndsvisningsbilde for en mod (Texture2D eller null).
func hent_bilde(rad: Dictionary, stor := false) -> Texture2D:
	var url := bilde_url(rad, stor)
	if url == "":
		return null
	if _bilde_cache.has(url):
		return _bilde_cache[url]
	var res: Array = await _hent(url)
	if res.is_empty():
		return null
	var bytes: PackedByteArray = res[3]
	var img := Image.new()
	var feil := ERR_FILE_UNRECOGNIZED
	if url.ends_with(".png"):
		feil = img.load_png_from_buffer(bytes)
	elif url.ends_with(".webp"):
		feil = img.load_webp_from_buffer(bytes)
	else:
		feil = img.load_jpg_from_buffer(bytes)
	if feil != OK:
		return null
	var tex := ImageTexture.create_from_image(img)
	_bilde_cache[url] = tex
	return tex


static func bilde_url(rad: Dictionary, stor := false) -> String:
	var media = rad.get("_aPreviewMedia", {})
	if typeof(media) != TYPE_DICTIONARY or not media.has("_aImages") or media._aImages.is_empty():
		return ""
	var b: Dictionary = media._aImages[0]
	var fil: String = b.get("_sFile530" if stor else "_sFile220", b.get("_sFile", ""))
	if fil == "":
		fil = b.get("_sFile", "")
	return "%s/%s" % [b.get("_sBaseUrl", ""), fil]


## Laster ned en fil til disk. fremdrift(lastet_ned: int, totalt: int) kalles underveis.
func last_ned(url: String, sti: String, fremdrift: Callable = Callable()) -> bool:
	var r := HTTPRequest.new()
	r.download_file = sti
	r.timeout = 900
	r.max_redirects = 10
	r.use_threads = true
	add_child(r)
	if r.request(url, HODER) != OK:
		r.queue_free()
		return false
	var st := {"ferdig": false, "res": [0, 0]}
	r.request_completed.connect(func(a, b, _c, _d):
		st.res = [a, b]
		st.ferdig = true)
	while not st.ferdig:
		if fremdrift.is_valid():
			fremdrift.call(r.get_downloaded_bytes(), r.get_body_size())
		await get_tree().create_timer(0.1, true, false, true).timeout
	r.queue_free()
	return st.res[0] == HTTPRequest.RESULT_SUCCESS and st.res[1] == 200


func _hent(url: String) -> Array:
	var r := HTTPRequest.new()
	r.timeout = 20
	r.max_redirects = 10
	add_child(r)
	if r.request(url, HODER) != OK:
		r.queue_free()
		return []
	var res: Array = await r.request_completed
	r.queue_free()
	if res[0] != HTTPRequest.RESULT_SUCCESS or res[1] != 200:
		push_warning("[erdetmod] GameBanana-feil %s (%s): %s" % [res[1], res[0], url])
		return []
	return res


## Gjør om GameBanana-HTML til BBCode for RichTextLabel.
static func html_til_bbcode(html: String) -> String:
	var t := html
	for par in [["<br>", "\n"], ["<br/>", "\n"], ["<br />", "\n"], ["</p>", "\n\n"], ["<li>", "• "], ["</li>", "\n"],
			["<b>", "[b]"], ["</b>", "[/b]"], ["<strong>", "[b]"], ["</strong>", "[/b]"],
			["<i>", "[i]"], ["</i>", "[/i]"], ["<em>", "[i]"], ["</em>", "[/i]"],
			["</h1>", "\n"], ["</h2>", "\n"], ["</h3>", "\n"]]:
		t = t.replace(par[0], par[1])
	var re := RegEx.create_from_string("<[^>]+>")
	t = re.sub(t, "", true)
	for par in [["&amp;", "&"], ["&lt;", "<"], ["&gt;", ">"], ["&quot;", "\""], ["&#39;", "'"], ["&nbsp;", " "]]:
		t = t.replace(par[0], par[1])
	return t.strip_edges()

extends RefCounted
const I18n=preload("res://scripts/i18n.gd")
const PATH := "user://tilt_settings.cfg"
const DEFAULTS := {"bgm":true,"sfx":true,"vibration":true,"hints":true,"effects":true,"bgm_volume":0.5,"sfx_volume":0.6,"sensitivity":1.0,"invert_x":false,"invert_y":false,"quality":"auto","language":"ja","text_size":"standard","pro_owned":false,"axis_portrait":-1,"axis_landscape":-1}
var values: Dictionary
var records := {}
var path: String
var last_error: Error = OK
var recovered := false

func _init(saved_path := PATH) -> void:
	path = saved_path
	load_data()

func clean_values(raw: Dictionary) -> Dictionary:
	var result := DEFAULTS.duplicate()
	for k in DEFAULTS:
		var v: Variant = raw.get(k,DEFAULTS[k])
		if DEFAULTS[k] is float:
			if (v is float or v is int) and is_finite(float(v)):
				result[k] = clampf(float(v),0.6,1.5) if k=="sensitivity" else clampf(float(v),0.0,1.0)
		elif typeof(v)==typeof(DEFAULTS[k]):
			result[k]=v
	for key in ["axis_portrait","axis_landscape"]:
		if int(result[key])< -1 or int(result[key])>7:result[key]=-1
	if result.quality not in ["auto","low","medium","high"]: result.quality="auto"
	if not I18n.is_supported(String(result.language)): result.language="ja"
	if result.text_size not in ["standard","large","xlarge"]: result.text_size="standard"
	# The UI offers exactly these three sensitivity levels.
	var best := 1.0
	for level in [0.6,1.0,1.5]:
		if absf(result.sensitivity-level)<absf(result.sensitivity-best): best=level
	result.sensitivity=best
	return result

func load_data() -> void:
	values=DEFAULTS.duplicate()
	records={}
	recovered=false
	last_error=OK
	var c:=ConfigFile.new()
	if not FileAccess.file_exists(path): return
	last_error=c.load(path)
	if last_error==OK and not valid_config(c): last_error=ERR_FILE_CORRUPT
	if last_error!=OK:
		c=ConfigFile.new()
		if not FileAccess.file_exists(path+".bak") or c.load(path+".bak")!=OK or not valid_config(c): return
		recovered=true
	var raw: Dictionary={}
	for k in DEFAULTS: raw[k]=c.get_value("settings",k,DEFAULTS[k])
	values=clean_values(raw)
	if c.has_section("records"):
		for id in c.get_section_keys("records"):
			var v: Variant = c.get_value("records",id,0.0)
			if (v is float or v is int) and is_finite(float(v)) and v>=0: records[id]=float(v)

func valid_config(c: ConfigFile) -> bool:
	return c.has_section("settings") and c.has_section_key("settings","language") and c.has_section_key("settings","sensitivity")

func save_data() -> Error:
	values=clean_values(values)
	var c:=ConfigFile.new()
	for k in values: c.set_value("settings",k,values[k])
	for id in records:
		var v: Variant=records[id]
		if (v is float or v is int) and is_finite(float(v)) and v>=0: c.set_value("records",id,v)
	# Verify a same-directory temporary file before replacing the live file.
	var tmp:=path+".tmp"
	last_error=c.save(tmp)
	if last_error!=OK: return last_error
	var verified:=ConfigFile.new()
	last_error=verified.load(tmp)
	if last_error==OK and not valid_config(verified): last_error=ERR_FILE_CORRUPT
	if last_error!=OK:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))
		return last_error
	# Backup only a readable prior version; never replace a good backup with corrupt data.
	if FileAccess.file_exists(path) and not recovered:
		var old:=ConfigFile.new()
		if old.load(path)==OK and valid_config(old):
			var bak_tmp:=path+".bak.tmp"
			last_error=old.save(bak_tmp)
			if last_error==OK:
				last_error=DirAccess.rename_absolute(ProjectSettings.globalize_path(bak_tmp),ProjectSettings.globalize_path(path+".bak"))
			if last_error!=OK:
				DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))
				return last_error
	last_error=DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp),ProjectSettings.globalize_path(path))
	if last_error==OK: recovered=false
	else: DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))
	return last_error

func record(id: String, score: float) -> bool:
	var prior: float=float(records.get(id,0.0))
	if not is_finite(score) or score<=prior: return false
	records[id]=score
	if save_data()==OK: return true
	if prior>0: records[id]=prior
	else: records.erase(id)
	return false

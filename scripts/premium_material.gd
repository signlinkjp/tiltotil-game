extends RefCounted
# HD procedural albedo/normal maps are fetched only in High graphics mode.
# Lower tiers retain the original textures and lightweight material path.
static func apply(m:StandardMaterial3D,path:String,quality:String)->void:
	if quality=="high":
		var file:=path.get_file()
		var hd:="res://assets/textures/hd/"+file
		var normal:=hd.get_basename()+"_normal.png"
		if ResourceLoader.exists(hd):path=hd
		if ResourceLoader.exists(normal):
			m.normal_enabled=true
			m.normal_texture=load(normal)
			m.normal_scale=0.78
	m.albedo_texture=load(path)
	m.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC if quality=="high" else BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

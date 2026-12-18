class_name PartTierStyle
extends RefCounted

## Central tier (0-3) -> color mapping for every part list in the game.
##
## Tier source of truth:
##   * Weapons carry an explicit `rarity` 0-3 (WeaponPart.rarity / inventory path).
##   * Armor / frames have no rarity field, so the tier is derived from the
##     catalog `type` label (and `name` as fallback):
##       T3 legendary = Valkyrion (cyan, MonoTacticalStyle.VALKYRION)
##       T2 rare      = Wanzer / Vagrant / High-Mobility / Light Plating / Medium / Pre-Cog
##       T1 uncommon  = Heavy (incl. Super Heavy)
##       T0 common    = everything else (Standard / Light Armor ...)
##
## Rows look the same everywhere (style "B09", TierRowStyle): the name stays in
## the normal text colour, the tier colour fades in from the left, and a short
## bar plus the tier code ("T3") sit in front of the name. The code keeps working
## when more tiers are added; add their colours to TIER_COLORS.
##   * ItemList rows: apply_itemlist_row() (drawn behind the text by TierListDecor)
##   * Button rows (loot picker, safehouse): style_button()

const TIER_NAMES: Array[String] = ["COMMON", "UNCOMMON", "RARE", "LEGENDARY"]

const TIER_COLORS: Array[Color] = [
	Color(0.62, 0.65, 0.68, 1.0), # T0 common — gray
	Color(0.25, 0.85, 0.45, 1.0), # T1 uncommon — green
	Color(0.66, 0.50, 1.00, 1.0), # T2 rare — violet (kept clear of Valkyrion cyan)
	MonoTacticalStyle.VALKYRION,  # T3 legendary (Valkyrion) — the theme's reward cyan
]



static var _spacer_cache: Dictionary = {}
static var _row_style_cache: Dictionary = {}


static func tier_name(tier: int) -> String:
	return TIER_NAMES[clampi(tier, 0, TIER_NAMES.size() - 1)]


## Colour of a tier. Tiers past the palette reuse its last colour until they
## get their own; the row's tier code still tells them apart.
static func tier_color(tier: int) -> Color:
	return TIER_COLORS[clampi(tier, 0, TIER_COLORS.size() - 1)]


## Text form of a tier for logs and plain text ("[T3 LEGENDARY]"). Rows show
## the tier with TierRowStyle instead.
static func tier_tag(tier: int) -> String:
	return "[T%d %s]" % [maxi(tier, 0), tier_name(tier)]


# --- tier resolution -------------------------------------------------------

static func _type_string(info: Dictionary) -> String:
	var t := str(info.get("type", ""))
	var n := str(info.get("name", info.get("part_name", "")))
	return (t + " " + n).to_lower()


## Armor instance / catalog entry -> tier 0-3.
static func armor_tier(info: Dictionary) -> int:
	if info.is_empty():
		return 0
	var s := _type_string(info)
	if s.contains("valkyrion"):
		return 3
	if s.contains("wanzer") or s.contains("vagrant") or s.contains("high-mobility") \
			or s.contains("high_mobility") or s.contains("light plating") \
			or s.contains("medium") or s.contains("pre-cog") or s.contains("pre_cog") \
			or s.contains("precog"):
		return 2
	if s.contains("heavy"):
		return 1
	return 0


## Inner-frame catalog entry -> tier 0-3.
static func frame_tier(info: Dictionary) -> int:
	if info.is_empty():
		return 0
	var s := _type_string(info)
	if s.contains("valkyrion"):
		return 3
	if s.contains("medium") or s.contains("pre-cog") or s.contains("pre_cog") \
			or s.contains("precog") or s.contains("vagrant") or s.contains("wanzer"):
		return 2
	if s.contains("heavy"):
		return 1
	return 0


## Weapon inventory dict -> tier 0-3. Prefers an explicit `rarity` key, falls
## back to loading the WeaponPart resource behind `path`.
static func weapon_tier(inv: Dictionary) -> int:
	if inv.is_empty():
		return 0
	if inv.has("rarity"):
		return clampi(int(inv["rarity"]), 0, 3)
	var path := str(inv.get("path", ""))
	if path != "" and ResourceLoader.exists(path):
		var res = load(path)
		if res != null and "rarity" in res:
			return clampi(int(res.rarity), 0, 3)
	return 0


## Battle-loot entry ({type, weapon/instance}) -> tier 0-3.
static func loot_entry_tier(entry: Dictionary) -> int:
	match str(entry.get("type", "")):
		"weapon":
			var w = entry.get("weapon")
			if w != null and "rarity" in w:
				return clampi(int(w.rarity), 0, 3)
			return 0
		"armor":
			var inst: Dictionary = entry.get("instance", {})
			return armor_tier(inst)
	return 0


# --- styling ---------------------------------------------------------------

## The shared row style for a tier and state (cached).
static func row_style(tier: int, state: int = TierRowStyle.State.NORMAL) -> TierRowStyle:
	tier = maxi(tier, 0)
	var key := tier * 10 + state
	if not _row_style_cache.has(key):
		var st := TierRowStyle.new()
		st.tier = tier
		st.state = state
		_row_style_cache[key] = st
	return _row_style_cache[key]


## Transparent icon that makes room for the bar and code in an ItemList row.
## One texture per tier, so the row's tier can be read back from its icon.
static func tier_spacer(tier: int) -> Texture2D:
	tier = maxi(tier, 0)
	if not _spacer_cache.has(tier):
		var img := Image.create(int(TierRowStyle.BADGE_WIDTH), 16, false, Image.FORMAT_RGBA8)
		img.fill(Color(0, 0, 0, 0))
		var tex := ImageTexture.create_from_image(img)
		tex.set_meta(&"tier", tier)
		_spacer_cache[tier] = tex
	return _spacer_cache[tier]


## Tier of a row whose icon is a tier_spacer, else -1.
static func tier_of_spacer(icon: Texture2D) -> int:
	if icon == null or not icon.has_meta(&"tier"):
		return -1
	return int(icon.get_meta(&"tier"))


## Styles one ItemList row as a tier row (fade, bar, code; name stays white).
## `meta` is an optional short grey info text drawn at the right of the row,
## such as "HP 150 · 28.0 KG".
static func apply_itemlist_row(list: ItemList, row: int, tier: int, meta: String = "") -> void:
	if list == null or row < 0 or row >= list.item_count:
		return
	list.set_item_icon(row, tier_spacer(tier))
	var decor := TierListDecor.attach(list)
	if decor != null and decor.is_node_ready():
		decor.set_row_meta(row, meta)
	elif decor != null:
		decor.ready.connect(func() -> void: decor.set_row_meta(row, meta), CONNECT_ONE_SHOT)


## The grey info text of a tier row, or "".
static func row_meta(list: ItemList, row: int) -> String:
	if list == null or not list.has_meta(TierListDecor.META):
		return ""
	var decor = list.get_meta(TierListDecor.META)
	return decor.row_meta(row) if is_instance_valid(decor) else ""


## Styles a Button as a tier row.
static func style_button(btn: Button, tier: int) -> void:
	if btn == null:
		return
	btn.add_theme_stylebox_override("normal", row_style(tier, TierRowStyle.State.NORMAL))
	btn.add_theme_stylebox_override("hover", row_style(tier, TierRowStyle.State.HOVER))
	btn.add_theme_stylebox_override("pressed", row_style(tier, TierRowStyle.State.SELECTED))
	btn.add_theme_stylebox_override("hover_pressed", row_style(tier, TierRowStyle.State.SELECTED))
	btn.add_theme_stylebox_override("disabled", row_style(tier, TierRowStyle.State.DISABLED))
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.add_theme_font_override("font", MonoTacticalStyle.FONT_MEDIUM)
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		btn.add_theme_color_override(key, MonoTacticalStyle.TEXT_MAIN)
	btn.add_theme_color_override("font_disabled_color", MonoTacticalStyle.TEXT_DISABLED)

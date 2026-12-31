class_name AboutTab
extends SettingsTab
## Game and scenery versions, and the people behind the scenery and the cars.

const CREDITS := "https://github.com/sboily/project-valley/blob/main/CREDITS.md"

var _version: Label
var _update: Button


func _init(menu: Menu) -> void:
	super(menu)
	add_theme_constant_override("separation", 14)
	var header := _add_row(18)
	header.custom_minimum_size.y = 68
	header.add_child(Look.brand())
	_version = Look.label("", 18, Look.MUTED)
	_version.name = "version"
	_version.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_version)
	_update = Look.button("", ProgramVersion.open_page, 17)
	_update.name = "update"
	_update.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(_update)
	Packs.change.connect(refresh)
	refresh()
	_add_credits()


func refresh() -> void:
	_version.text = MenuPage.version_text()
	MenuPage.refresh_update(_update)


func _add_credits() -> void:
	var line := ColorRect.new()
	line.color = Look.LINE
	line.custom_minimum_size.y = 1
	add_child(line)
	var heading := _add_row(10)
	var title := Look.label(tr("Credits and licences"), 25, Look.TEXT, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(title)
	heading.add_child(Look.button(tr("Full credits on GitHub"), OS.shell_open.bind(CREDITS), 16, 10))
	var credits := _add_grid(2, 36, 16)
	_credit(credits, tr("Roads and buildings"), tr("© OpenStreetMap contributors (ODbL) and IGN"))
	_credit(credits, tr("Terrain and photos"), "© IGN (Licence Ouverte 2.0)")
	_credit(credits, tr("Bus timetables"), "AltiGo · ZOU ! (Licence Ouverte 2.0)")
	_credit(credits, tr("Cars (modified)"), "Car Concept, Eric Chadwick / DGG (CC BY 4.0)")
	_credit(credits, tr("Via Stunt Rally 3"), tr("ollitei (CC BY), lubomircenovsky (CC BY-SA 3.0), Neubi, clarabox and irokrhus (CC0)"))
	_credit(credits, tr("Passers-by"), "Microsoft Rocketbox (MIT)")
	_credit(credits, tr("Rain"), "Overcast, Alan Fischer (MIT)")
	_credit(credits, tr("Night sky"), tr("NASA/Goddard SVS, ESA/Gaia/DPAC and Yale Bright Star Catalogue"))
	_credit(credits, tr("Clouds and materials"), "Poly Haven (CC0)")
	_credit(credits, tr("Typeface"), "Overpass, Red Hat (SIL Open Font License 1.1)")
	_credit(credits, tr("Game engine"), "Godot Engine (MIT) · Jolt Physics (MIT)")


static func _credit(grid: GridContainer, category: String, names: String) -> void:
	grid.add_child(Look.label(category, 17, Look.MUTED, true))
	var label := Look.label(names, 17, Look.TEXT)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	grid.add_child(label)

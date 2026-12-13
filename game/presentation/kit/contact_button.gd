extends VBoxContainer
## The one "Contact us" button (services/contact_us.gd): it opens a mail draft to the owner,
## and when no mail app opens it shows the address as text the player can select and copy.
## Settings help, the store's problem card, the Pollen store and its claim card all add this.
## Looks: the secondary button of presentation/control_theme.gd, no new look.
const PlayerCopy = preload("res://presentation/player_copy.gd")
const ThemeRules = preload("res://presentation/control_theme.gd")
const ContactUs = preload("res://services/contact_us.gd")

var button: Button
var note: Label
var address: LineEdit
var _reference := ""

func _init(reference: String = "") -> void:
	name = "ContactUs"
	_reference = reference
	button = Button.new()
	button.name = "ContactUsButton"
	button.text = PlayerCopy.CONTACT_BUTTON
	button.custom_minimum_size.y = 54
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.mouse_filter = Control.MOUSE_FILTER_PASS
	ThemeRules.secondary(button)
	button.pressed.connect(press)
	add_child(button)
	note = Label.new()
	note.name = "ContactUsNote"
	note.text = PlayerCopy.CONTACT_NO_MAIL
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.visible = false
	add_child(note)
	address = LineEdit.new()
	address.name = "ContactUsAddress"
	address.text = ContactUs.ADDRESS
	address.editable = false
	address.context_menu_enabled = true
	address.custom_minimum_size.y = 48
	address.visible = false
	add_child(address)

## The reference for the next draft (a failing code changes as screens do).
func set_reference(reference: String) -> void:
	_reference = reference

func press() -> void:
	if ContactUs.open(_reference):
		note.visible = false
		address.visible = false
		return
	note.visible = true
	address.visible = true
	DisplayServer.clipboard_set(ContactUs.ADDRESS)

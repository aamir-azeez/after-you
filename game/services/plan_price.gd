extends RefCounted
## The yearly Full Journey price spread over twelve months, written the way the
## store wrote the yearly price: same symbol, spacing, separators and decimals.
## The store sends the price as text plus its exact amount (`price_micros`).
## The text's digits must agree with that amount, or the figure is not trusted
## and this says "" (the card then hides the line). Nothing here is a price of
## the app's own: it only divides what the store named by twelve.
const MONTHS := 12.0
static var _run := RegEx.create_from_string("[0-9](?:[0-9.,' \u00a0\u202f\u2009]*[0-9])?")

## "$0.83" for a yearly package of "$9.99", or "" when it cannot be said exactly.
@warning_ignore("integer_division")
static func per_month(package: Dictionary) -> String:
	var text := str(package.get("price", ""))
	var micros := int(package.get("price_micros", 0))
	if package.get("period") != "year" or micros <= 0: return ""
	var runs := _run.search_all(text)
	if runs.size() != 1: return ""
	var found: RegExMatch = runs[0]
	var run := found.get_string()
	var digits := ""
	for character: String in run:
		if character >= "0" and character <= "9": digits += character
	# How many decimals the store wrote: the one count under which the text's digits are the exact amount.
	var decimals := -1
	for count: int in [0, 2, 3, 1]:
		if absi(int(digits) - roundi(micros / 1000000.0 * pow(10.0, count))) == 0 and (count == 0 or _separator_before(run, count) != ""):
			decimals = count
			break
	if decimals < 0: return ""
	var point := _separator_before(run, decimals) if decimals > 0 else ""
	var whole_text := run.substr(0, run.length() - decimals - (1 if decimals > 0 else 0))
	var group := ""
	for character: String in whole_text:
		if character < "0" or character > "9":
			if group != "" and group != character: return ""
			group = character
	if group != "" and group == point: return ""
	var scale := pow(10.0, decimals)
	var units := roundi(micros / MONTHS / 1000000.0 * scale)
	var whole := str(int(units / int(scale)))
	var fraction := str(units % int(scale)).pad_zeros(decimals) if decimals > 0 else ""
	if group != "":
		var grouped := ""
		for index: int in whole.length():
			if index > 0 and (whole.length() - index) % 3 == 0: grouped += group
			grouped += whole[index]
		whole = grouped
	var number := whole + (point + fraction if decimals > 0 else "")
	return text.substr(0, found.get_start()) + number + text.substr(found.get_end())

## The character just before the last `count` digits, if it is a separator.
static func _separator_before(run: String, count: int) -> String:
	if run.length() <= count: return ""
	var character := run[run.length() - count - 1]
	return character if (character < "0" or character > "9") else ""

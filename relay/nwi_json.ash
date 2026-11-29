// nwi_json.ash -- writing JSON by hand, correctly.
//
// Two functions, lifted out of nwi_api.ash when a second thing needed to
// answer in JSON. They are here rather than there because nwi_api.ash is a
// relay script with a main() and cannot be imported -- so anything that stayed
// in it could only ever have one caller, and the quoting below is exactly the
// sort of thing that must not be written twice.
//
// ASH HAS NO JSON WRITER. There is no to_json(), so every string that goes to
// the page goes through nwiQuote() and the correctness of the page's parse
// rests on it alone.

// EVERY CONTROL CHARACTER, not the two that were thought of.
//
// A newline and a tab were escaped; a CARRIAGE RETURN was not, and a raw one
// inside a JSON string is not valid JSON. The page does JSON.parse() in a try
// and answers a failure with "The script did not answer. Is it installed?" --
// so one character in a nickname or a shelf's name took the console out
// entirely and blamed the install for it.
//
// The range rather than a list: anything below 0x20 is illegal there, and
// naming three of them is how the fourth gets in. Replaced with a space rather
// than escaped as \u00XX, because none of them is anything the host wants to
// read -- this is a name, not a document.
//
// The backslash and the quote still have to be ESCAPED and not replaced: they
// are legal in a name and only need to survive the quoting. Backslash first,
// or the escapes added by the next line get escaped themselves.
string nwiQuote(string text) {
	string out = text;
	out = out.replace_string("\\", "\\\\");
	out = out.replace_string("\"", "\\\"");
	out = create_matcher("[\\x00-\\x1F]", out).replace_all(" ");
	return "\"" + out + "\"";
}

void nwiComma(buffer out, boolean first) {
	if (!first) out.append(",");
}

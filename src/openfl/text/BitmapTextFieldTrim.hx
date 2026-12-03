package openfl.text;

/** Controls how BitmapTextField derives line height from its fonts/glyphs. */
enum abstract BitmapTextFieldTrim(String) from String to String {
	var NONE = "none";
	var INK = "ink";
}

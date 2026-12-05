package openfl.text;

/**
 * Possible BitmapTextField align modes.
 */
#if (haxe_ver >= 4.0) enum #else @:enum #end abstract BitmapTextFieldVerticalAlign(String) from String {
	var BASELINE = "baseline";
	var TOP = "top";
	var MIDDLE = "middle";
	var BOTTOM = "bottom";
}

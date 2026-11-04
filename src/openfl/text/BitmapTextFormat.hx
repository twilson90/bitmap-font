package openfl.text;

/**
 * The BitmapTextFormat class holds the visual formatting information for
 * a BitmapTextField: font, glyph scale, color, spacing, alignment and
 * distance-field outline settings.
 *
 * Container-level settings (background, border, padding, wrap, autoSize,
 * pixelSnapping) remain on BitmapTextField itself.
 *
 * A single BitmapTextFormat instance may be assigned to several
 * BitmapTextField instances. Every field subscribes to the format and
 * will invalidate itself whenever the format changes.
 */
class BitmapTextFormat {
	@:noCompletion private var __listeners:Array<Void->Void> = [];

	/** The BitmapFont used to render text. */
	public var font(default, set):BitmapFont;

	/** Horizontal alignment: LEFT, CENTER or RIGHT. */
	public var alignH(default, set):BitmapTextFieldAlignH = LEFT;

	/** Vertical alignment: TOP, MIDDLE or BOTTOM. */
	public var alignV(default, set):BitmapTextFieldAlignV = TOP;

	/** Text tint color, or null to use the font's native colors. */
	public var color(default, set):Null<UInt> = null;

	/** Whether kerning pairs are applied. */
	public var kerning(default, set):Bool = true;

	/** Multiplier applied to font metrics and glyph size. */
	public var size(default, set):Float = 1.0;

	/** Extra spacing between glyphs (in scaled pixels). */
	public var letterSpacing(default, set):Float = 0.0;

	/** Extra spacing between lines (in scaled pixels). */
	public var lineSpacing(default, set):Float = 0.0;

	/** Number of space glyphs a tab character expands to. */
	public var numSpacesInTab(default, set):Int = 4;

	/** Outline color for distance-field rendering. */
	public var outlineColor(default, set):Null<UInt> = null;

	/** Outline width for distance-field rendering (glyph units). */
	public var outlineWidth(default, set):Float = 0.0;

	/** Distance-field weight (1.0 = normal). */
	public var weight(default, set):Float = 1.0;

	/** Whether texture smoothing is enabled. */
	public var smoothing(default, set):Bool = true;

	private static var __default(get, never):BitmapTextFormat;
	private static var ___default:BitmapTextFormat;

	public function new(?font:BitmapFont, ?size:Float = 1.0, ?textColor:Null<UInt> = null, ?alignH:BitmapTextFieldAlignH = LEFT,
			?alignV:BitmapTextFieldAlignV = TOP, ?kerning:Bool = true, ?letterSpacing:Float = 0.0, ?lineSpacing:Float = 0.0, ?numSpacesInTab:Int = 4,
			?outlineColor:Null<UInt> = null, ?outlineWidth:Float = 0.0, ?weight:Float = 1.0, ?smoothing:Bool = true) {
		this.font = (font != null) ? font : BitmapFont.getDefaultFont();
		this.size = size;
		this.color = textColor;
		this.alignH = alignH;
		this.alignV = alignV;
		this.kerning = kerning;
		this.letterSpacing = letterSpacing;
		this.lineSpacing = lineSpacing;
		this.numSpacesInTab = numSpacesInTab;
		this.outlineColor = outlineColor;
		this.outlineWidth = outlineWidth;
		this.weight = weight;
		this.smoothing = smoothing;
	}

	/** Returns an independent copy of this format. */
	public function clone():BitmapTextFormat {
		return new BitmapTextFormat(font, size, color, alignH, alignV, kerning, letterSpacing, lineSpacing, numSpacesInTab, outlineColor, outlineWidth,
			weight, smoothing);
	}

	// ---- observer API (used by BitmapTextField) -----------------------------

	@:noCompletion public function __subscribe(listener:Void->Void):Void {
		if (__listeners.indexOf(listener) == -1)
			__listeners.push(listener);
	}

	@:noCompletion public function __unsubscribe(listener:Void->Void):Void {
		__listeners.remove(listener);
	}

	inline function __change():Void {
		for (l in __listeners.copy())
			l();
	}

	// ---- property setters ---------------------------------------------------

	function set_font(value:BitmapFont):BitmapFont {
		if (font != value && value != null) {
			font = value;
			__change();
		}
		return value;
	}

	function set_alignH(value:BitmapTextFieldAlignH):BitmapTextFieldAlignH {
		if (alignH != value) {
			alignH = value;
			__change();
		}
		return value;
	}

	function set_alignV(value:BitmapTextFieldAlignV):BitmapTextFieldAlignV {
		if (alignV != value) {
			alignV = value;
			__change();
		}
		return value;
	}

	function set_color(value:Null<UInt>):Null<UInt> {
		if (color != value) {
			color = value;
			__change();
		}
		return value;
	}

	function set_kerning(value:Bool):Bool {
		if (kerning != value) {
			kerning = value;
			__change();
		}
		return value;
	}

	function set_size(value:Float):Float {
		value = Math.abs(value);
		if (size != value) {
			size = value;
			__change();
		}
		return value;
	}

	function set_letterSpacing(value:Float):Float {
		if (letterSpacing != value) {
			letterSpacing = value;
			__change();
		}
		return value;
	}

	function set_lineSpacing(value:Float):Float {
		if (lineSpacing != value) {
			lineSpacing = value;
			__change();
		}
		return value;
	}

	function set_numSpacesInTab(value:Int):Int {
		if (numSpacesInTab != value && value > 0) {
			numSpacesInTab = value;
			__change();
		}
		return value;
	}

	function set_outlineColor(value:Null<UInt>):Null<UInt> {
		if (outlineColor != value) {
			outlineColor = value;
			__change();
		}
		return value;
	}

	function set_outlineWidth(value:Float):Float {
		value = Math.abs(value);
		if (outlineWidth != value) {
			outlineWidth = value;
			__change();
		}
		return value;
	}

	function set_weight(value:Float):Float {
		if (weight != value) {
			weight = value;
			__change();
		}
		return value;
	}

	function set_smoothing(value:Bool):Bool {
		if (smoothing != value) {
			smoothing = value;
			__change();
		}
		return value;
	}

	static inline function get___default():BitmapTextFormat {
		if (___default == null)
			___default = new BitmapTextFormat();
		return ___default;
	}
}

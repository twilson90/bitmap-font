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
	/** The BitmapFont used to render text. */
	public var font:BitmapFont;

	/** Horizontal alignment: LEFT, CENTER or RIGHT. */
	public var alignH:BitmapTextFieldAlignH = LEFT;

	/** Vertical alignment: TOP, MIDDLE or BOTTOM. */
	public var alignV:BitmapTextFieldAlignV = TOP;

	/** Text tint color, or null to use the font's native colors. */
	public var color:Null<UInt> = null;

	/** Whether kerning pairs are applied. */
	public var kerning:Bool = true;

	public var size:Float = 12.0;

	/** Extra spacing between glyphs (in scaled pixels). */
	public var letterSpacing:Float = 0.0;

	/** Extra spacing between lines (in scaled pixels). */
	public var lineSpacing:Float = 0.0;

	/** Number of space glyphs a tab character expands to. */
	public var numSpacesInTab:Int = 4;

	/** Outline color for distance-field rendering. */
	public var outlineColor:Null<UInt> = null;

	/** Outline width for distance-field rendering (glyph units). */
	public var outlineWidth:Float = 0.0;

	/** Glow color for distance-field rendering. */
	public var glowColor:Null<UInt> = null;

	/** Glow width for distance-field rendering (screen pixels). */
	public var glowWidth:Float = 0.0;

	/** Distance-field weight (1.0 = normal). */
	public var weight:Float = 1.0;

	/** Whether texture smoothing is enabled. */
	public var smoothing:Bool = true;

	public var emScale(get, never):Float;

	private static var __default(get, never):BitmapTextFormat;
	private static var ___default:BitmapTextFormat;

	public function new(?font:BitmapFont, ?size:Float = 12.0, ?textColor:Null<UInt> = null, ?alignH:BitmapTextFieldAlignH = LEFT,
			?alignV:BitmapTextFieldAlignV = TOP, ?kerning:Bool = true, ?letterSpacing:Float = 0.0, ?lineSpacing:Float = 0.0) {
		var isDefault = font == null;
		this.font = isDefault ? BitmapFont.getDefaultFont() : font;
		this.size = isDefault ? 7 : size;
		this.color = textColor;
		this.alignH = alignH;
		this.alignV = alignV;
		this.kerning = kerning;
		this.letterSpacing = letterSpacing;
		this.lineSpacing = lineSpacing;
	}

	private inline function get_emScale():Float
		return font.size > 0 ? size / font.size : size;

	/** Returns an independent copy of this format. */
	public function clone():BitmapTextFormat {
		var copy = new BitmapTextFormat(font, size, color, alignH, alignV, kerning, letterSpacing, lineSpacing);

		copy.numSpacesInTab = numSpacesInTab;
		copy.outlineColor = outlineColor;
		copy.outlineWidth = outlineWidth;
		copy.glowColor = glowColor;
		copy.glowWidth = glowWidth;
		copy.weight = weight;
		copy.smoothing = smoothing;

		return copy;
	}

	// ---- property setters ---------------------------------------------------

	static inline function get___default():BitmapTextFormat {
		if (___default == null)
			___default = new BitmapTextFormat();
		return ___default;
	}
}

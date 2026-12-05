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
	public var align:BitmapTextFieldAlign = LEFT;

	/** Vertical alignment: TOP, MIDDLE or BOTTOM. */
	public var verticalAlign:BitmapTextFieldVerticalAlign = BASELINE;

	/** Text tint color, or null to use the font's native colors. */
	public var color:Null<UInt> = null;

	/** Whether kerning pairs are applied. */
	public var kerning:Bool = true;

	public var size:Float = 12.0;

	/** Extra spacing between glyphs (in scaled pixels). */
	public var letterSpacing:Float = 0.0;

	/** Extra spacing between lines (in scaled pixels). */
	public var lineSpacing:Float = 0.0;

	/** CSS-style line height. Equal to size means no extra leading; larger values add half the difference above and below each line. */
	public var lineHeight:Null<Float> = null;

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

	/** Glyph scale derived from the requested size and the font's embedded scale. */
	private inline function get_emScale():Float {
		if (font == null || font.size <= 0)
			return size;
		var scale = font.scale > 0 ? font.scale : 1;
		return size * scale / font.size;
	}

	public function new(?font:BitmapFont, ?size:Float = 12.0, ?textColor:Null<UInt> = null, ?align:BitmapTextFieldAlign = LEFT,
			?verticalAlign:BitmapTextFieldVerticalAlign = TOP, ?kerning:Bool = true, ?letterSpacing:Float = 0.0, ?lineSpacing:Float = 0.0,
			?lineHeight:Float = null) {
		var isDefault = font == null;
		this.font = isDefault ? BitmapFont.getDefaultFont() : font;
		this.size = isDefault ? 7 : size;
		this.color = textColor;
		this.align = align;
		this.verticalAlign = verticalAlign;
		this.kerning = kerning;
		this.letterSpacing = letterSpacing;
		this.lineSpacing = lineSpacing;
		this.lineHeight = lineHeight;
	}

	/** Returns an independent copy of this format. */
	public function clone():BitmapTextFormat {
		var copy = new BitmapTextFormat();

		copy.font = font;
		copy.size = size;
		copy.color = color;
		copy.align = align;
		copy.verticalAlign = verticalAlign;
		copy.kerning = kerning;
		copy.letterSpacing = letterSpacing;
		copy.lineSpacing = lineSpacing;
		copy.lineHeight = lineHeight;
		copy.numSpacesInTab = numSpacesInTab;
		copy.outlineColor = outlineColor;
		copy.outlineWidth = outlineWidth;
		copy.glowColor = glowColor;
		copy.glowWidth = glowWidth;
		copy.weight = weight;
		copy.smoothing = smoothing;

		return copy;
	}

	public function equals(other:BitmapTextFormat):Bool {
		if (other == null)
			return false;
		if (this == other)
			return true;
		return font == other.font
			&& size == other.size
			&& color == other.color
			&& align == other.align
			&& verticalAlign == other.verticalAlign
			&& kerning == other.kerning
			&& letterSpacing == other.letterSpacing
			&& lineSpacing == other.lineSpacing
			&& lineHeight == other.lineHeight
			&& numSpacesInTab == other.numSpacesInTab
			&& outlineColor == other.outlineColor
			&& outlineWidth == other.outlineWidth
			&& glowColor == other.glowColor
			&& glowWidth == other.glowWidth
			&& weight == other.weight
			&& smoothing == other.smoothing;
	}
}

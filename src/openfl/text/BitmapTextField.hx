package openfl.text;

import openfl.display._internal.FlashRenderer;
import openfl.display.PixelSnapping;
import openfl.display.Sprite;
import openfl.display.Tile;
import openfl.display.Tilemap;
import openfl.events.RenderEvent;
import openfl.geom.ColorTransform;
import openfl.geom.Matrix;
import openfl.geom.Rectangle;
#if lime
import lime.math.ARGB;
#end
#if !flash
import openfl.display.DisplayObjectShader;
#end

@:access(openfl.geom.Matrix)
@:access(openfl.geom.Rectangle)
@:access(openfl.geom.ColorTransform)
@:access(openfl.display.Tilemap)
@:access(openfl.text.BitmapTextFormat)
class BitmapTextField extends Sprite #if flash implements IDisplayObject #end {
	static private var tempColorTransform:ColorTransform = new ColorTransform();

	private var __lines:Array<BitmapTextFieldLine> = [];
	private var __lineWidths:Array<Float> = [];
	private var __fieldWidth:Float = 100.0;
	private var __fieldHeight:Float = 100.0;
	private var __textWidth:Float = 0.0;
	private var __textHeight:Float = 0.0;
	private var __numLines:Int = 0;
	private var __layoutDirty:Bool = true;
	private var __graphicsDirty:Bool = true;
	private var __tilemapDirty:Bool = true;

	// one tilemap per format, plus the font we built it against
	private var __tilemaps:Map<BitmapTextFormat, Tilemap> = new Map();
	private var __tilemapFonts:Map<BitmapTextFormat, BitmapFont> = new Map();

	private var __formatListener:Void->Void;
	private var __spans:Array<BitmapTextSpan> = [];

	public var format(default, set):BitmapTextFormat;
	public var spans(default, set):Array<BitmapTextSpan>;

	// container / layout (unchanged)
	public var text(default, set):String = "";
	public var wrap(default, set):BitmapTextFieldWrapMode = NONE;
	public var autoSizeH(default, set):Bool = false;
	public var autoSizeV(default, set):Bool = true;
	public var padding(default, set):Float = 0;
	public var backgroundColor(default, set):Null<UInt> = null;
	public var borderColor(default, set):Null<UInt> = null;
	public var borderWidth(default, set):Float = 1;
	public var pixelSnapping(default, set):PixelSnapping = AUTO;
	public var color(default, set):Null<UInt> = null;

	public var textWidth(get, null):Float;
	public var textHeight(get, null):Float;
	public var numLines(get, null):Int;
	public var lineHeight(get, null):Float;
	public var spaceWidth(get, null):Float;
	public var tabWidth(get, null):Float;
	public var paddingAndBorder(get, null):Float;

	public function new(?format:BitmapTextFormat, text:String = "", pixelSnapping:PixelSnapping = AUTO) {
		super();
		__formatListener = __onFormatChange;
		this.format = format ?? BitmapTextFormat.__default;
		this.text = text;
		this.pixelSnapping = pixelSnapping;
		#if flash
		FlashRenderer.register(this);
		#else
		addEventListener(RenderEvent.RENDER_OPENGL, __onRender);
		__customRenderClear = false;
		#end
	}

	override private function __cleanup():Void {
		super.__cleanup();
		if (format != null)
			format.__unsubscribe(__formatListener);
		for (s in __spans)
			if (s.format != null)
				s.format.__unsubscribe(__formatListener);
		for (k in __tilemaps.keys()) {
			#if flash FlashRenderer.unregister(__tilemaps.get(k)); #end
		}
		#if flash
		FlashRenderer.unregister(this);
		#else
		removeEventListener(RenderEvent.RENDER_OPENGL, __onRender);
		#end
	}

	// ---- format plumbing ----------------------------------------------------
	private function set_format(value:BitmapTextFormat):BitmapTextFormat {
		if (value == null)
			value = new BitmapTextFormat();
		if (format != value) {
			if (format != null)
				format.__unsubscribe(__formatListener);
			format = value;
			format.__subscribe(__formatListener);
			__layoutDirty = true;
			__tilemapDirty = true;
		}
		return value;
	}

	private function __onFormatChange():Void {
		__layoutDirty = true;
		__tilemapDirty = true;
	}

	// ---- spans --------------------------------------------------------------
	private function set_spans(value:Array<BitmapTextSpan>):Array<BitmapTextSpan> {
		for (s in __spans)
			s.__onChange = null;
		__spans = (value != null) ? value : [];
		for (s in __spans)
			s.__onChange = __onSpanChange;
		__rewireFormatSubscriptions();
		__layoutDirty = true;
		__tilemapDirty = true;
		return __spans;
	}

	public function addSpan(start:Int, end:Int, spanFormat:BitmapTextFormat):BitmapTextSpan {
		var span = new BitmapTextSpan(start, end, spanFormat, __onSpanChange);
		__spans.push(span);
		__rewireFormatSubscriptions();
		__layoutDirty = true;
		__tilemapDirty = true;
		return span;
	}

	public function removeSpan(span:BitmapTextSpan):Void {
		if (__spans.remove(span)) {
			span.__onChange = null;
			__rewireFormatSubscriptions();
			__layoutDirty = true;
			__tilemapDirty = true;
		}
	}

	public function clearSpans():Void {
		for (s in __spans)
			s.__onChange = null;
		__spans = [];
		__rewireFormatSubscriptions();
		__layoutDirty = true;
		__tilemapDirty = true;
	}

	private function __onSpanChange():Void {
		__rewireFormatSubscriptions();
		__layoutDirty = true;
		__tilemapDirty = true;
	}

	private function __rewireFormatSubscriptions():Void {
		if (format != null)
			format.__unsubscribe(__formatListener);
		for (s in __spans)
			if (s.format != null)
				s.format.__unsubscribe(__formatListener);
		if (format != null)
			format.__subscribe(__formatListener);
		for (s in __spans)
			if (s.format != null)
				s.format.__subscribe(__formatListener);
	}

	/**
	 * Later spans override earlier ones (CSS cascade). Out-of-range indices
	 * fall through to the default format.
	 */
	private function __formatAt(index:Int):BitmapTextFormat {
		var i = __spans.length;
		while (--i >= 0) {
			var s = __spans[i];
			if (index >= s.start && index < s.end)
				return s.format;
		}
		return format;
	}

	// ---- layout -------------------------------------------------------------
	private function __updateLayout():Void {
		if (!__layoutDirty)
			return;

		__lines = [];
		__lineWidths = [];

		var maxWidth = autoSizeH ? Math.POSITIVE_INFINITY : (__fieldWidth - 2 * paddingAndBorder);

		var curLine = new BitmapTextFieldLine();
		var lineWidth = 0.0;
		var lastBreakIndex = -1;
		var lastBreakWidth = 0.0;
		var lastBreakLineLen = 0;

		var len = text.length;
		var i = 0;
		var prevCharCode = -1;
		var prevFmt:BitmapTextFormat = null;
		var charCode:Int;
		var fmt:BitmapTextFormat;
		var charWidth:Float;
		var isWhiteSpace:Bool;
		var isBreakable:Bool;
		var nextWidth:Float;
		var kerning:Float;

		while (i < len) {
			charCode = text.charCodeAt(i);
			fmt = __formatAt(i);
			isWhiteSpace = false;

			switch (charCode) {
				case BitmapFont.newLineCode:
					__pushLine(curLine, lineWidth);
					curLine = new BitmapTextFieldLine();
					lineWidth = 0.0;
					lastBreakIndex = -1;
					prevCharCode = -1;
					prevFmt = null;
					i++;
					continue;
				case BitmapFont.spaceCode:
					isWhiteSpace = true;
					charWidth = fmt.font.spaceWidth * fmt.size;
				case BitmapFont.tabCode:
					isWhiteSpace = true;
					charWidth = fmt.font.spaceWidth * fmt.numSpacesInTab * fmt.size;
				default:
					charWidth = fmt.font.glyphs.exists(charCode) ? fmt.font.glyphs.get(charCode).xadvance * fmt.size : 0.0;
			}

			kerning = 0.0;
			if (prevCharCode >= 0 && prevFmt != null && fmt.kerning && prevFmt.font == fmt.font) {
				kerning = fmt.font.getKerning(prevCharCode, charCode) * fmt.size;
			}

			nextWidth = lineWidth + charWidth + fmt.letterSpacing * fmt.size + kerning;

			var needsBreak = nextWidth > maxWidth;
			isBreakable = false;

			switch (wrap) {
				case CHAR:
					isBreakable = true;
				case WORD:
					isBreakable = isWhiteSpace;
				default:
					needsBreak = false;
			}

			if (isBreakable) {
				lastBreakIndex = i;
				lastBreakWidth = lineWidth;
				lastBreakLineLen = curLine.length();
			}

			if (needsBreak) {
				if (lastBreakLineLen == 0) {
					// No usable break point recorded since the last wrap (WORD wrap
					// with no whitespace yet, or CHAR wrap where the breakable char
					// is the overflowing one). Must force progress or we loop on
					// i = lastBreakIndex + 1 = 0 forever.
					if (curLine.length() == 0) {
						// Current char alone exceeds maxWidth — force-emit it as
						// its own line so we can advance past it.
						curLine.add(charCode, fmt);
						__pushLine(curLine, nextWidth);
						curLine = new BitmapTextFieldLine();
						lineWidth = 0.0;
						i++;
						prevCharCode = -1;
						prevFmt = null;
					} else {
						// We have buffered content but no break point — flush what
						// we have and retry the current char on the new line.
						__pushLine(curLine, lineWidth);
						curLine = new BitmapTextFieldLine();
						lineWidth = 0.0;
						lastBreakIndex = -1;
						prevCharCode = -1;
						prevFmt = null;
						// i intentionally unchanged — retry this char
					}
					continue;
				}

				// Normal break at the recorded break point
				var trimmed = new BitmapTextFieldLine();
				for (j in 0...lastBreakLineLen)
					trimmed.add(curLine.codes[j], curLine.formats[j]);
				__pushLine(trimmed, lastBreakWidth);

				curLine = new BitmapTextFieldLine();
				lineWidth = 0.0;
				i = lastBreakIndex + 1;
				lastBreakIndex = -1;
				prevCharCode = -1;
				prevFmt = null;
				continue;
			}

			curLine.add(charCode, fmt);
			lineWidth = nextWidth;
			i++;
			prevCharCode = charCode;
			prevFmt = fmt;
		}

		if (curLine.length() > 0)
			__pushLine(curLine, lineWidth);

		__numLines = __lines.length;
		__textWidth = 0.0;
		var totalHeight = 0.0;
		for (i in 0...__numLines) {
			var line = __lines[i];
			if (__lineWidths[i] > __textWidth)
				__textWidth = __lineWidths[i];
			var lh = 0.0;
			for (j in 0...line.formats.length) {
				var f = line.formats[j];
				var h = f.font.lineHeight * f.size;
				if (h > lh)
					lh = h;
			}
			if (lh <= 0)
				lh = format.font.lineHeight * format.size;
			line.height = lh;
			totalHeight += lh;
			if (i < __numLines - 1)
				totalHeight += format.lineSpacing;
		}
		__textHeight = totalHeight;

		var p = paddingAndBorder;
		if (autoSizeV) {
			__fieldHeight = __textHeight + 2 * p;
			__graphicsDirty = true;
		}
		if (autoSizeH) {
			__fieldWidth = __textWidth + 2 * p;
			__graphicsDirty = true;
		}

		__tilemapDirty = true;
		__layoutDirty = false;
	}

	private function __pushLine(line:BitmapTextFieldLine, width:Float):Void {
		line.alignH = (line.formats.length > 0) ? line.formats[0].alignH : format.alignH;
		__lines.push(line);
		__lineWidths.push(width);
	}

	// ---- graphics -----------------------------------------------------------
	private function __updateGraphics():Void {
		if (!__graphicsDirty)
			return;
		graphics.clear();
		if (backgroundColor != null || borderColor != null) {
			if (backgroundColor != null)
				graphics.beginFill(backgroundColor & 0x00FFFFFF, ((backgroundColor >> 24) & 0xFF) / 255);
			if (borderColor != null)
				graphics.lineStyle(1, borderColor & 0x00FFFFFF, ((borderColor >> 24) & 0xFF) / 255);
			graphics.drawRect(0, 0, __fieldWidth, __fieldHeight);
		}
		__graphicsDirty = false;
	}

	// ---- tilemaps -----------------------------------------------------------
	private function __updateTilemap():Void {
		if (!__tilemapDirty)
			return;

		var w = Math.ceil(__fieldWidth);
		var h = Math.ceil(__fieldHeight);

		// Collect formats actually referenced by current text
		var usedFormats:Array<BitmapTextFormat> = [];
		for (line in __lines) {
			for (fmt in line.formats) {
				if (usedFormats.indexOf(fmt) == -1)
					usedFormats.push(fmt);
			}
		}

		// Drop tilemaps for formats no longer in use
		var toRemove:Array<BitmapTextFormat> = [];
		for (k in __tilemaps.keys())
			if (usedFormats.indexOf(k) == -1)
				toRemove.push(k);
		for (k in toRemove) {
			var tm = __tilemaps.get(k);
			removeChild(tm);
			#if flash FlashRenderer.unregister(tm); #end
			__tilemaps.remove(k);
			__tilemapFonts.remove(k);
		}

		// Create or reuse tilemaps (recreate when the format's font changed)
		for (fmt in usedFormats) {
			var tm = __tilemaps.get(fmt);
			var storedFont = __tilemapFonts.get(fmt);
			var needsRecreate = tm == null || storedFont != fmt.font;

			if (needsRecreate) {
				if (tm != null) {
					removeChild(tm);
					#if flash FlashRenderer.unregister(tm); #end
				}
				tm = new Tilemap(w, h, fmt.font.tileset, fmt.smoothing);
				#if flash
				FlashRenderer.register(tm);
				#else
				tm.shader = new BitmapTextFieldShader();
				#end
				addChild(tm);
				__tilemaps.set(fmt, tm);
				__tilemapFonts.set(fmt, fmt.font);
			} else {
				tm.removeTiles();
				tm.width = w;
				tm.height = h;
				tm.smoothing = isDF(fmt) ? true : fmt.smoothing;
			}
			tm.pixelSnapping = pixelSnapping;
			tm.visible = false;
		}

		if (__numLines > 0) {
			var p = paddingAndBorder;

			// Field-level vertical alignment comes from the first line's
			// first character (deterministic; documented behavior).
			var firstFmt = (__lines[0].formats.length > 0) ? __lines[0].formats[0] : format;
			var oy:Float;
			switch (firstFmt.alignV) {
				case MIDDLE:
					oy = (__fieldHeight - __textHeight) / 2 - p;
				case BOTTOM:
					oy = (__fieldHeight - __textHeight) - p;
				default:
					oy = p;
			}

			for (li in 0...__numLines) {
				var line = __lines[li];
				var lineWidth = __lineWidths[li];
				var lineFmt = (line.formats.length > 0) ? line.formats[0] : format;

				var ox = Math.abs(lineFmt.font.minOffsetX) * lineFmt.size;
				switch (line.alignH) {
					case CENTER:
						ox += (__fieldWidth - lineWidth) / 2 - p;
					case RIGHT:
						ox += (__fieldWidth - lineWidth) - p;
					default:
						ox += p;
				}

				var cx = ox;
				var cy = oy;
				var prevCharCode = -1;
				var prevFmt:BitmapTextFormat = null;

				for (j in 0...line.length()) {
					var code = line.codes[j];
					var fmt = line.formats[j];
					var tm = __tilemaps.get(fmt);

					var k = 0.0;
					if (prevCharCode >= 0 && prevFmt != null && fmt.kerning && prevFmt.font == fmt.font) {
						k = fmt.font.getKerning(prevCharCode, code) * fmt.size;
					}

					switch (code) {
						case BitmapFont.spaceCode:
							cx += fmt.font.spaceWidth * fmt.size;
						case BitmapFont.tabCode:
							cx += fmt.font.spaceWidth * fmt.numSpacesInTab * fmt.size;
						default:
							var glyph = fmt.font.glyphs.get(code);
							if (glyph != null && tm != null) {
								var tile = new Tile(glyph.tileID);
								tile.x = cx + glyph.xoffset * fmt.size;
								tile.y = cy + glyph.yoffset * fmt.size;
								tile.scaleX = tile.scaleY = fmt.size;
								tm.addTile(tile);
								tm.visible = true;
								cx += glyph.xadvance * fmt.size;
							}
					}

					cx += fmt.letterSpacing * fmt.size;
					cx += k;

					prevCharCode = code;
					prevFmt = fmt;
				}

				oy += line.height + format.lineSpacing;
			}
		}

		// Per-tilemap shader / color
		for (fmt in usedFormats) {
			var tm = __tilemaps.get(fmt);
			// field-level color overrides every span/default format's color
			var effectiveColor:Null<UInt> = (this.color != null) ? this.color : fmt.color;

			if (isDF(fmt)) {
				var shader:BitmapTextFieldShader = cast tm.shader;
				var fillColor:ARGB = effectiveColor == null ? 0xffffffff : effectiveColor;
				var outlineCol:ARGB = fmt.outlineColor == null ? 0xff000000 : fmt.outlineColor;

				shader.distanceFieldType.value = [
					switch fmt.font.distanceFieldType {
						case DistanceFieldType.MSDF:
							1;
						case DistanceFieldType.SDF:
							2;
						case DistanceFieldType.PSDF:
							3;
						default:
							0;
					}
				];
				shader.distanceRange.value = [fmt.font.distanceRange];
				shader.fillColor.value = [fillColor.r / 255, fillColor.g / 255, fillColor.b / 255, fillColor.a / 255];
				shader.outlineColor.value = [outlineCol.r / 255, outlineCol.g / 255, outlineCol.b / 255, outlineCol.a / 255];
				shader.outlineWidth.value = [fmt.outlineWidth / fmt.size];
				shader.weight.value = [fmt.weight];
			} else {
				if (effectiveColor != null) {
					tempColorTransform.color = effectiveColor;
					tempColorTransform.alphaMultiplier = ((effectiveColor >> 24) & 0xFF) / 255;
				}
				tm.transform.colorTransform = tempColorTransform;
			}
		}

		__tilemapDirty = false;
	}

	// ---- width/height -------------------------------------------------------
	#if !flash
	@:noCompletion private override function set_width(value:Float):Float
	#else
	#if (haxe_ver >= 4.3) override #else @:setter(width) #end private function set_width(value:Float):#if (haxe_ver >= 4.3) Float #else Void #end
	#end
	{
		if (value != width) {
			__fieldWidth = value;
			__layoutDirty = true;
			__graphicsDirty = true;
		}
		#if (haxe_ver >= 4.3) return value; #end
	}

	#if !flash
	@:noCompletion private override function set_height(value:Float):Float
	#else
	#if (haxe_ver >= 4.3) override #else @:setter(height) #end private function set_height(value:Float):#if (haxe_ver >= 4.3) Float #else Void #end
	#end
	{
		if (value != height) {
			__fieldHeight = value;
			__layoutDirty = true;
			__graphicsDirty = true;
		}
		#if (haxe_ver >= 4.3) return value; #end
	}

	// ---- container setters --------------------------------------------------
	private function set_text(value:String):String {
		if (value != text && value != null) {
			text = value;
			__layoutDirty = true;
		}
		return value;
	}

	private function set_wrap(value:BitmapTextFieldWrapMode):BitmapTextFieldWrapMode {
		if (wrap != value) {
			wrap = value;
			__layoutDirty = true;
		}
		return wrap;
	}

	private function set_autoSizeH(value:Bool):Bool {
		if (autoSizeH != value) {
			autoSizeH = value;
			__layoutDirty = true;
		}
		return autoSizeH;
	}

	private function set_autoSizeV(value:Bool):Bool {
		if (autoSizeV != value) {
			autoSizeV = value;
			__layoutDirty = true;
		}
		return autoSizeV;
	}

	private function set_padding(value:Float):Float {
		if (value != padding) {
			padding = value;
			__layoutDirty = true;
		}
		return value;
	}

	private function set_pixelSnapping(value:PixelSnapping):PixelSnapping {
		if (pixelSnapping != value) {
			pixelSnapping = value;
			__tilemapDirty = true;
		}
		return value;
	}

	private function set_backgroundColor(value:Null<UInt>):Null<UInt> {
		if (backgroundColor != value) {
			backgroundColor = value;
			__graphicsDirty = true;
		}
		return value;
	}

	private function set_borderColor(value:Null<UInt>):Null<UInt> {
		if (borderColor != value) {
			borderColor = value;
			__graphicsDirty = true;
		}
		return value;
	}

	private function set_borderWidth(value:Float):Float {
		value = Math.abs(value);
		if (borderWidth != value) {
			borderWidth = value;
			__layoutDirty = true;
		}
		return value;
	}

	private function set_color(value:Null<UInt>):Null<UInt> {
		if (color != value) {
			color = value;
			__tilemapDirty = true; // color is applied per-tilemap, not per-layout
		}
		return value;
	}

	// ---- metrics ------------------------------------------------------------
	private function get_textWidth():Float {
		__updateLayout();
		return __textWidth;
	}

	private function get_textHeight():Float {
		__updateLayout();
		return __textHeight;
	}

	private function get_numLines():Int {
		__updateLayout();
		return __numLines;
	}

	private inline function get_lineHeight():Float
		return format.font.lineHeight * format.size;

	private inline function get_tabWidth():Float
		return format.font.spaceWidth * format.numSpacesInTab * format.size;

	private inline function get_spaceWidth():Float
		return format.font.spaceWidth * format.size;

	private inline function get_paddingAndBorder():Float {
		if (borderColor != null)
			return padding * borderWidth;
		return padding;
	}

	private inline function isDF(fmt:BitmapTextFormat):Bool {
		return #if flash false; #else fmt.font.distanceFieldType != NONE; #end
	}

	// ---- render hooks -------------------------------------------------------
	#if flash
	@:noCompletion private function __renderFlash():Void {
		__updateLayout();
		__updateGraphics();
		__updateTilemap();
		for (k in __tilemaps.keys())
			__tilemaps.get(k).__renderFlash();
	}
	#else
	@:noCompletion private override function __getOwnBounds(rect:Rectangle, matrix:Matrix, exStroke = false):Void {
		__updateLayout();
		var bounds = Rectangle.__pool.get();
		bounds.setTo(0, 0, __fieldWidth, __fieldHeight);
		if (matrix != null)
			bounds.__transform(bounds, matrix);
		rect.__expand(bounds.x, bounds.y, bounds.width, bounds.height);
		Rectangle.__pool.release(bounds);
	}

	@:noCompletion private function __onRender(e:RenderEvent):Void {
		__updateLayout();
		__updateGraphics();
		__updateTilemap();
	}
	#end
}

@:noCompletion class BitmapTextFieldLine {
	public var codes:Array<Int> = [];
	public var formats:Array<BitmapTextFormat> = [];
	public var height:Float = 0;
	public var alignH:BitmapTextFieldAlignH = LEFT;

	public function new() {}

	public inline function length():Int
		return codes.length;

	public inline function add(code:Int, fmt:BitmapTextFormat):Void {
		codes.push(code);
		formats.push(fmt);
	}
}

#if !flash
class BitmapTextFieldShader extends DisplayObjectShader {
	@:glFragmentHeader("
uniform int distanceFieldType;
uniform float distanceRange;
uniform float weight;
uniform vec4 fillColor;
uniform vec4 outlineColor;
uniform float outlineWidth;

float median(vec3 rgb) {
	return max(min(rgb.r, rgb.g), min(max(rgb.r, rgb.g), rgb.b));
}
		")
	@:glFragmentBody("
vec4 color = openfl_baseColor();

if (distanceFieldType != 0) {
	float sd   = median(color.rgb) - 0.5;
	float dist = sd * distanceRange;
	float w    = fwidth(dist);
	float base = 1.0 - weight;
	float inner = smoothstep(base - w, base + w, dist);
	float o = min(outlineWidth / distanceRange, 1.0);
	float outer = smoothstep(base - w - o, base + w - o, dist);
	float outline = outer - inner;
	vec4 fillCol    = fillColor    * inner;
	vec4 outlineCol = outlineColor * outline;
	color = outlineCol + fillCol * (1.0 - outline);
}

gl_FragColor = openfl_applyColorModifier(color);
	")
	public function new() {
		super();
	}
}
#end

class BitmapTextSpan {
	public var start(default, set):Int = 0;
	public var end(default, set):Int = 0; // exclusive
	public var format(default, set):BitmapTextFormat;

	@:noCompletion public var __onChange:Void->Void;

	public function new(start:Int, end:Int, format:BitmapTextFormat, ?onChange:Void->Void) {
		this.__onChange = onChange;
		this.start = start;
		this.end = end;
		this.format = format;
	}

	public inline function length():Int
		return end - start;

	public inline function contains(index:Int):Bool
		return index >= start && index < end;

	private function set_start(v:Int):Int {
		if (start != v) {
			start = v;
			if (__onChange != null)
				__onChange();
		}
		return v;
	}

	private function set_end(v:Int):Int {
		if (end != v) {
			end = v;
			if (__onChange != null)
				__onChange();
		}
		return v;
	}

	private function set_format(v:BitmapTextFormat):BitmapTextFormat {
		if (format != v) {
			format = v;
			if (__onChange != null)
				__onChange();
		}
		return v;
	}
}

package openfl.text;

import openfl.display._internal.FlashRenderer;
import openfl.display.PixelSnapping;
import openfl.display.Sprite;
import openfl.display.Tile;
import openfl.display.Tilemap;
import openfl.events.RenderEvent;
import openfl.events.Event;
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
@:access(openfl.text.BitmapTextFieldLine)
class BitmapTextField extends Sprite #if flash implements IDisplayObject #end {
	private static var __defaultTextFormat:BitmapTextFormat;
	private static var __tempColorTransform:ColorTransform = new ColorTransform();
	private static inline var TILEMAP_PADDING:Int = 1;

	private var __lines:Array<BitmapTextFieldLine> = [];
	private var __lineWidths:Array<Float> = [];
	private var __lineVisualWidths:Array<Float> = [];
	private var __lineInkLefts:Array<Float> = [];
	private var __lineInkRights:Array<Float> = [];
	private var __fieldWidth:Float = 100.0;
	private var __fieldHeight:Float = 100.0;
	private var __textWidth:Float = 0.0;
	private var __textHeight:Float = 0.0;
	private var __inkWidth:Float = 100.0;
	private var __inkHeight:Float = 100.0;
	private var __inkLeft:Float = 0.0;
	private var __inkTop:Float = 0.0;
	private var __inkRight:Float = 0.0;
	private var __inkBottom:Float = 0.0;
	private var __hasInk:Bool = false;
	private var __numLines:Int = 0;
	private var __layoutDirty:Bool = true;
	private var __metricsDirty:Bool = true;
	private var __graphicsDirty:Bool = true;
	private var __tilemapDirty:Bool = true;
	private var __clipRect:Rectangle = new Rectangle();
	private var __hasScrollRect:Bool = false;

	// one tilemap per format reference (each range format is a distinct clone)
	private var __tilemaps:Map<BitmapTextFormat, Tilemap> = new Map();
	private var __tilemapFonts:Map<BitmapTextFormat, BitmapFont> = new Map();

	// sorted, non-overlapping [start, end) ranges
	private var __textFormatRanges:Array<BitmapTextFormatRange> = [];

	public var defaultTextFormat(default, set):BitmapTextFormat;
	public var strutFormat(default, set):Null<BitmapTextFormat> = null;

	public var text(default, set):String = "";
	public var wrap(default, set):BitmapTextFieldWrapMode = NONE;
	public var trim(default, set):BitmapTextFieldTrim = NONE;
	public var autoWidth(default, set):Bool = true;
	public var autoHeight(default, set):Bool = true;
	public var padding(default, set):Float = 0;
	public var backgroundColor(default, set):Null<UInt> = null;
	public var borderColor(default, set):Null<UInt> = null;
	public var borderWidth(default, set):Float = 1;
	public var pixelSnapping(default, set):PixelSnapping = NEVER;
	public var color(default, set):Null<UInt> = null;
	public var justify(default, set):Bool = false;

	public var textWidth(get, null):Float;
	public var textHeight(get, null):Float;
	public var numLines(get, null):Int;
	public var spaceWidth(get, null):Float;
	public var tabWidth(get, null):Float;
	public var paddingAndBorder(get, null):Float;

	public function new(?format:BitmapTextFormat, text:String = "", pixelSnapping:PixelSnapping = NEVER) {
		super();
		initialize();
		this.defaultTextFormat = format ?? __defaultTextFormat;
		this.text = text;
		this.pixelSnapping = pixelSnapping;
		#if flash
		addEventListener(Event.ADDED_TO_STAGE, __onAddedToStage);
		removeEventListener(Event.REMOVED_FROM_STAGE, __onRemovedFromStage);
		#end
	}

	#if flash
	private function __onAddedToStage(event:Event):Void {
		FlashRenderer.register(this);
	}

	private function __onRemovedFromStage(event:Event):Void {
		for (k in __tilemaps.keys()) {
			#if flash FlashRenderer.unregister(__tilemaps.get(k)); #end
		}
		FlashRenderer.unregister(this);
	}
	#end

	// ---- format -------------------------------------------------------------

	/**
	 * Assign the field default format. The supplied value is cloned, so later
	 * mutation of the caller's object has no effect on this field. To mutate
	 * the field's format, grab a local, edit, then reassign:
	 *
	 *     var f = field.format;
	 *     f.size = 24;
	 *     field.format = f;
	 */
	private function set_defaultTextFormat(value:BitmapTextFormat):BitmapTextFormat {
		if (value == null)
			value = new BitmapTextFormat();
		if (defaultTextFormat != null && defaultTextFormat.equals(value))
			return defaultTextFormat;
		var clone = value.clone();
		defaultTextFormat = clone;
		__layoutDirty = true;
		__tilemapDirty = true;
		return clone;
	}

	private function set_strutFormat(value:Null<BitmapTextFormat>):Null<BitmapTextFormat> {
		if (value == null) {
			if (strutFormat == null)
				return null;
			strutFormat = null;
		} else {
			if (strutFormat != null && strutFormat.equals(value))
				return strutFormat;
			strutFormat = value.clone();
		}
		__layoutDirty = true;
		__tilemapDirty = true;
		return strutFormat;
	}

	// ---- text format ranges -------------------------------------------------

	/** Binary search over sorted, non-overlapping ranges. Falls through to the field default. */
	private function __formatAt(index:Int):BitmapTextFormat {
		var lo = 0;
		var hi = __textFormatRanges.length - 1;
		while (lo <= hi) {
			var mid = (lo + hi) >> 1;
			var r = __textFormatRanges[mid];
			if (index < r.start) {
				hi = mid - 1;
			} else if (index >= r.end) {
				lo = mid + 1;
			} else {
				return r.format;
			}
		}
		return defaultTextFormat;
	}

	/**
	 * Apply a format to a range of the current text.
	 *
	 * Flash semantics:
	 *   - both indices -1 -> the entire field
	 *   - one index       -> the single character at that index
	 *   - both indices    -> inclusive range [beginIndex, endIndex]
	 *
	 * Overlapping existing ranges are truncated or split; the new range's
	 * format is cloned so external mutation cannot pollute the field.
	 */
	public function setTextFormat(value:BitmapTextFormat, beginIndex:Int = -1, endIndex:Int = -1):Void {
		if (value == null)
			value = new BitmapTextFormat();

		// Whole field: swap the default and drop all overrides.
		if (beginIndex < 0 && endIndex < 0) {
			__textFormatRanges = [];
			this.defaultTextFormat = value; // set_format clones
			return;
		}

		var len = text.length;
		if (beginIndex < 0)
			beginIndex = 0;
		if (endIndex < 0)
			endIndex = len;
		if (beginIndex > endIndex) {
			var t = beginIndex;
			beginIndex = endIndex;
			endIndex = t;
		}
		if (beginIndex < 0)
			beginIndex = 0;
		if (endIndex > len)
			endIndex = len;
		if (beginIndex > endIndex)
			return; // empty text, empty range, fully out of bounds

		var fmt = value.clone();
		var a = beginIndex;
		var b = endIndex; // exclusive

		// Truncate / split any ranges that overlap [a, b).
		var next:Array<BitmapTextFormatRange> = [];
		for (r in __textFormatRanges) {
			if (r.end <= a || r.start >= b) {
				next.push(r);
			} else {
				if (r.start < a)
					next.push(new BitmapTextFormatRange(r.format, r.start, a));
				if (r.end > b)
					next.push(new BitmapTextFormatRange(r.format, b, r.end));
			}
		}
		next.push(new BitmapTextFormatRange(fmt, a, b));
		next.sort(function(x, y) return x.start - y.start);
		__textFormatRanges = next;

		__layoutDirty = true;
		__tilemapDirty = true;
	}

	/**
	 * Return a copy of the effective format at the given position. Flash-style
	 * inclusive range; when only beginIndex is supplied, queries that char.
	 * Mutating the returned format has no effect on the field.
	 */
	public function getTextFormat(beginIndex:Int = -1, endIndex:Int = -1):BitmapTextFormat {
		var len = text.length;

		if (beginIndex < 0 && endIndex < 0) {
			return (len > 0 ? __formatAt(0) : defaultTextFormat).clone();
		}

		if (beginIndex < 0)
			beginIndex = endIndex;
		else if (endIndex < 0)
			endIndex = beginIndex;
		if (beginIndex > endIndex) {
			var t = beginIndex;
			beginIndex = endIndex;
			endIndex = t;
		}
		if (beginIndex < 0 || beginIndex >= len)
			return defaultTextFormat.clone();

		return __formatAt(beginIndex).clone();
	}

	private function __updateScrollRect():Void {
		// if (!autoWidth || !autoHeight) {
		// 	__clipRect.setTo(0, 0, Math.max(0, __fieldWidth), Math.max(0, __fieldHeight));
		// 	scrollRect = __clipRect;
		// 	__hasScrollRect = true;
		// } else if (__hasScrollRect) {
		// 	scrollRect = null;
		// 	__hasScrollRect = false;
		// }
	}

	// ---- layout -------------------------------------------------------------
	private function __updateLayout():Void {
		if (__layoutDirty) {
			__rebuildLayout();
			__layoutDirty = false;
			__metricsDirty = true; // layout output feeds metrics
		}
		if (__metricsDirty) {
			__recomputeMetrics();
			__metricsDirty = false;
		}
		__updateScrollRect();
	}

	/** Character iteration → lines, __textWidth, __textHeight, line ascent/descent. */
	private function __rebuildLayout():Void {
		__lines = [];
		__lineWidths = [];
		__lineVisualWidths = [];
		__lineInkLefts = [];
		__lineInkRights = [];

		var maxWidth = autoWidth ? Math.POSITIVE_INFINITY : (__fieldWidth - 2 * paddingAndBorder);

		var curLine = new BitmapTextFieldLine();
		var lineWidth = 0.0;
		var lineVisualWidth = 0.0; // <-- ADDED

		var lastBreakIndex = -1;
		var lastBreakWidth = 0.0;
		var lastBreakLineLen = 0;
		var lastBreakVisualWidth = 0.0; // <-- ADDED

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
		var glyph:BitmapFontGlyph;

		while (i < len) {
			charCode = text.charCodeAt(i);
			fmt = __formatAt(i);
			isWhiteSpace = false;
			glyph = fmt.font.getGlyph(charCode);

			switch (charCode) {
				case BitmapFont.newLineCode:
					__pushLine(curLine, lineWidth, lineVisualWidth);
					curLine = new BitmapTextFieldLine();
					lineWidth = 0.0;
					lineVisualWidth = 0.0;
					lastBreakIndex = -1;
					lastBreakLineLen = 0;
					prevCharCode = -1;
					prevFmt = null;
					i++;
					continue;
				case BitmapFont.spaceCode:
					isWhiteSpace = true;
					charWidth = fmt.font.spaceWidth * fmt.emScale;
				case BitmapFont.tabCode:
					isWhiteSpace = true;
					charWidth = fmt.font.spaceWidth * fmt.numSpacesInTab * fmt.emScale;
				default:
					charWidth = glyph != null ? glyph.xadvance * fmt.emScale : 0.0;
			}

			kerning = 0.0;
			if (prevCharCode >= 0 && prevFmt != null && fmt.kerning && prevFmt.font == fmt.font) {
				kerning = fmt.font.getKerning(prevCharCode, charCode) * fmt.emScale;
			}

			nextWidth = lineWidth + charWidth + fmt.letterSpacing * fmt.emScale + kerning;

			// Track visual width (overhang)
			if (nextWidth > lineVisualWidth)
				lineVisualWidth = nextWidth;
			if (!isWhiteSpace && glyph != null) {
				var visualRight = lineWidth + (glyph.xoffset + glyph.width) * fmt.emScale;
				if (visualRight > lineVisualWidth)
					lineVisualWidth = visualRight;
			}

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
				lastBreakLineLen = curLine.length;
				lastBreakVisualWidth = lineVisualWidth;
			}

			if (needsBreak) {
				if (lastBreakIndex < 0) {
					// No usable break point since the last wrap.
					if (curLine.length == 0) {
						// Current char alone exceeds maxWidth — force-emit it.
						curLine.add(charCode, fmt);
						__pushLine(curLine, nextWidth, lineVisualWidth, true);
						curLine = new BitmapTextFieldLine();
						lineWidth = 0.0;
						lineVisualWidth = 0.0;
						i++;
						prevCharCode = -1;
						prevFmt = null;
					} else {
						// Buffered content but no break point — flush and retry.
						__pushLine(curLine, lineWidth, lineVisualWidth, true);
						curLine = new BitmapTextFieldLine();
						lineWidth = 0.0;
						lineVisualWidth = 0.0;
						prevCharCode = -1;
						prevFmt = null;
					}
					continue;
				}

				// Normal break at the recorded break point.
				var trimmed = new BitmapTextFieldLine();
				for (j in 0...lastBreakLineLen)
					trimmed.add(curLine.codes[j], curLine.formats[j]);
				__pushLine(trimmed, lastBreakWidth, lastBreakVisualWidth, true);
				curLine = new BitmapTextFieldLine();
				lineWidth = 0.0;
				lineVisualWidth = 0.0;
				i = (wrap == CHAR) ? lastBreakIndex : lastBreakIndex + 1;
				lastBreakIndex = -1;
				lastBreakLineLen = 0;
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

		if (curLine.length > 0)
			__pushLine(curLine, lineWidth, lineVisualWidth);

		__numLines = __lines.length;
		for (i in 0...__numLines)
			__measureLineInk(i, __lines[i], __lineWidths[i]);

		__textWidth = 0.0;
		var totalHeight = 0.0;
		for (i in 0...__numLines) {
			var line = __lines[i];

			var visualWidth = __lineVisualWidths[i];
			if (visualWidth > __textWidth)
				__textWidth = visualWidth;

			line.__getLineMetrics(strutFormat);
			totalHeight += line.height;
			if (i < __numLines - 1)
				totalHeight += line.lineSpacing;
		}

		__textHeight = totalHeight;
	}

	private function __recomputeMetrics():Void {
		var p = paddingAndBorder;
		var firstFmt = defaultTextFormat;
		var trimInk = trim == INK;

		if (autoHeight) {
			__fieldHeight = __textHeight + 2 * p;
			__graphicsDirty = true;
		}
		if (autoWidth) {
			__fieldWidth = __textWidth + 2 * p;
			__graphicsDirty = true;
		}

		__inkWidth = __fieldWidth;
		__inkHeight = __fieldHeight;
		__hasInk = false;
		if (trimInk) {
			__inkLeft = Math.POSITIVE_INFINITY;
			__inkTop = Math.POSITIVE_INFINITY;
			__inkRight = Math.NEGATIVE_INFINITY;
			__inkBottom = Math.NEGATIVE_INFINITY;
		}

		if (__numLines > 0) {
			var oy = switch (firstFmt.verticalAlign) {
				case MIDDLE: (__fieldHeight - __textHeight) / 2;
				case BOTTOM: __fieldHeight - p - __textHeight;
				default: p;
			};

			for (i in 0...__numLines) {
				var line = __lines[i];
				line.xs.resize(0);
				line.ys.resize(0);

				var lineWidth = __lineWidths[i];
				var lineInkLeft = __lineInkLefts[i];
				var visualWidth = __lineVisualWidths[i];
				var justified = justify && line.wrapped;

				var ox:Float;
				if (justified) {
					// justified lines always start at the left edge; remaining width
					// is distributed across break points below
					ox = p - lineInkLeft;
				} else {
					switch (line.align) {
						case CENTER:
							ox = (__fieldWidth - visualWidth) / 2 - lineInkLeft;
						case RIGHT:
							ox = __fieldWidth - p - visualWidth - lineInkLeft;
						default:
							ox = p - lineInkLeft;
					}
				}

				var justifySpacing:Float = 0;
				if (justified) {
					var stretchCount = 0;
					switch (wrap) {
						case WORD:
							for (m in 0...line.length) {
								var c = line.codes[m];
								if (c == BitmapFont.spaceCode || c == BitmapFont.tabCode)
									stretchCount++;
							}
						case CHAR:
							stretchCount = line.length - 1;
						default:
							stretchCount = 0;
					}
					if (stretchCount > 0) {
						var extra = (__fieldWidth - p) - (ox + lineWidth);
						if (extra > 0)
							justifySpacing = extra / stretchCount;
					}
				}

				var cx = ox;
				var cy = oy;
				var prevCharCode = -1;
				var prevFmt:BitmapTextFormat = null;

				for (j in 0...line.length) {
					var code = line.codes[j];
					var fmt = line.formats[j];

					var k = 0.0;
					if (prevCharCode >= 0 && prevFmt != null && fmt.kerning && prevFmt.font == fmt.font)
						k = fmt.font.getKerning(prevCharCode, code) * fmt.emScale;

					var tileX = cx;
					var tileY = cy;

					var glyph = fmt.font.getGlyph(code);
					if (glyph != null) {
						var s = fmt.emScale;
						tileX += glyph.xoffset * s;
						tileY += line.baseline - fmt.font.getBase() * s + glyph.yoffset * s;

						var right = tileX + glyph.width * s;
						var bottom = tileY + glyph.height * s;
						if (trimInk) {
							if (!__hasInk) {
								__inkLeft = tileX;
								__inkTop = tileY;
								__inkRight = right;
								__inkBottom = bottom;
								__hasInk = true;
							} else {
								__inkLeft = Math.min(__inkLeft, tileX);
								__inkTop = Math.min(__inkTop, tileY);
								__inkRight = Math.max(__inkRight, right);
								__inkBottom = Math.max(__inkBottom, bottom);
							}
						} else {
							__inkWidth = Math.max(__inkWidth, right);
							__inkHeight = Math.max(__inkHeight, bottom);
						}

						cx += glyph.xadvance * s;
					} else {
						// Spaces and tabs
						switch (code) {
							case BitmapFont.spaceCode:
								cx += fmt.font.spaceWidth * fmt.emScale;
							case BitmapFont.tabCode:
								cx += fmt.font.spaceWidth * fmt.numSpacesInTab * fmt.emScale;
						}
					}

					cx += fmt.letterSpacing * fmt.emScale;
					cx += k;

					if (justifySpacing > 0) {
						var stretchHere = switch (wrap) {
							case WORD: code == BitmapFont.spaceCode || code == BitmapFont.tabCode;
							case CHAR: j < line.length - 1;
							default: false;
						}
						if (stretchHere)
							cx += justifySpacing;
					}

					// Store the exact positions for __updateTilemap
					line.xs.push(tileX);
					line.ys.push(tileY);

					prevCharCode = code;
					prevFmt = fmt;
				}

				oy += line.height + line.lineSpacing;
			}
		}

		__applyInkTrim(p);
	}

	/** Final post-layout crop: positions are already calculated, so only ink bounds move. */
	private function __applyInkTrim(p:Float):Void {
		if (trim != INK || !__hasInk)
			return;

		var offsetX = __inkLeft - p;
		var offsetY = __inkTop - p;
		for (line in __lines) {
			for (k in 0...line.xs.length) {
				line.xs[k] -= offsetX;
				line.ys[k] -= offsetY;
			}
		}

		__textWidth = Math.max(0, __inkRight - __inkLeft);
		__textHeight = Math.max(0, __inkBottom - __inkTop);
		if (autoWidth)
			__fieldWidth = __textWidth + 2 * p;
		if (autoHeight)
			__fieldHeight = __textHeight + 2 * p;
		__inkWidth = __fieldWidth;
		__inkHeight = __fieldHeight;
		__graphicsDirty = true;
		__tilemapDirty = true;
	}

	/** Measures glyph bounds inside the font's SDF padding, in pen-relative coordinates. */
	private function __measureLineInk(index:Int, line:BitmapTextFieldLine, lineWidth:Float):Void {
		var minX = Math.POSITIVE_INFINITY;
		var maxX = Math.NEGATIVE_INFINITY;
		var cx = 0.0;
		var prevCharCode = -1;
		var prevFmt:BitmapTextFormat = null;

		for (j in 0...line.length) {
			var code = line.codes[j];
			var fmt = line.formats[j];
			var kerning = 0.0;
			if (prevCharCode >= 0 && prevFmt != null && fmt.kerning && prevFmt.font == fmt.font)
				kerning = fmt.font.getKerning(prevCharCode, code) * fmt.emScale;

			var glyph = fmt.font.getGlyph(code);
			if (glyph != null) {
				var s = fmt.emScale;
				var pad = fmt.font.paddingX * s;
				var tileLeft = cx + glyph.xoffset * s;
				var inkLeft = tileLeft + pad;
				var inkRight = tileLeft + glyph.width * s - pad;
				if (inkLeft < minX)
					minX = inkLeft;
				if (inkRight > maxX)
					maxX = inkRight;
				cx += glyph.xadvance * s;
			} else {
				switch (code) {
					case BitmapFont.spaceCode:
						cx += fmt.font.spaceWidth * fmt.emScale;
					case BitmapFont.tabCode:
						cx += fmt.font.spaceWidth * fmt.numSpacesInTab * fmt.emScale;
				}
			}

			cx += fmt.letterSpacing * fmt.emScale;
			cx += kerning;
			prevCharCode = code;
			prevFmt = fmt;
		}

		if (minX == Math.POSITIVE_INFINITY) {
			minX = 0;
			maxX = lineWidth;
		}

		__lineInkLefts[index] = minX;
		__lineInkRights[index] = maxX;
		__lineVisualWidths[index] = Math.max(0, maxX - minX);
	}

	private function __pushLine(line:BitmapTextFieldLine, width:Float, visualWidth:Float, wrapped:Bool = false):Void {
		if (line.formats.length == 0)
			line.formats.push(defaultTextFormat);
		line.align = line.formats[0].align;
		line.wrapped = wrapped;
		__lines.push(line);
		__lineWidths.push(width);
		__lineVisualWidths.push(visualWidth);
		__lineInkLefts.push(0);
		__lineInkRights.push(0);
		if (__lineWidths.length > 999) {
			throw "BitmapTextField: too many lines";
		}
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

		// Tilemaps must cover the full rect of every placed tile, not just the
		// text layout bounds. Special glyphs can extend well outside the line box.
		var tileMinX = Math.POSITIVE_INFINITY;
		var tileMinY = Math.POSITIVE_INFINITY;
		var tileMaxX = Math.NEGATIVE_INFINITY;
		var tileMaxY = Math.NEGATIVE_INFINITY;
		for (line in __lines) {
			for (j in 0...line.length) {
				var glyph = line.formats[j].font.getGlyph(line.codes[j]);
				if (glyph == null)
					continue;
				var s = line.formats[j].emScale;
				var x = line.xs[j];
				var y = line.ys[j];
				var right = x + glyph.width * s;
				var bottom = y + glyph.height * s;
				if (x < tileMinX)
					tileMinX = x;
				if (y < tileMinY)
					tileMinY = y;
				if (right > tileMaxX)
					tileMaxX = right;
				if (bottom > tileMaxY)
					tileMaxY = bottom;
			}
		}
		if (tileMinX == Math.POSITIVE_INFINITY) {
			tileMinX = 0;
			tileMinY = 0;
			tileMaxX = 0;
			tileMaxY = 0;
		}
		var tw = Math.ceil(tileMaxX - tileMinX) + 2 * TILEMAP_PADDING;
		var th = Math.ceil(tileMaxY - tileMinY) + 2 * TILEMAP_PADDING;

		var usedFormats:Array<BitmapTextFormat> = [];
		for (line in __lines)
			for (j in 0...line.length) {
				var fmt = line.formats[j];
				if (usedFormats.indexOf(fmt) == -1)
					usedFormats.push(fmt);
			}

		// Drop tilemaps for formats no longer in use.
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

		// Create or reuse.
		for (fmt in usedFormats) {
			var tm = __tilemaps.get(fmt);
			var needsRecreate = tm == null || __tilemapFonts.get(fmt) != fmt.font;

			if (needsRecreate) {
				if (tm != null) {
					removeChild(tm);
					#if flash FlashRenderer.unregister(tm); #end
				}
				tm = new Tilemap(tw, th, fmt.font.tileset);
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
				tm.width = tw;
				tm.height = th;
			}
			tm.x = tileMinX - TILEMAP_PADDING;
			tm.y = tileMinY - TILEMAP_PADDING;
			tm.pixelSnapping = NEVER;
			tm.smoothing = __isDF(fmt) ? true : fmt.smoothing;
		}

		// Just place the tiles using the pre-calculated coordinates
		for (line in __lines) {
			for (j in 0...line.length) {
				var code = line.codes[j];
				var fmt = line.formats[j];
				var tm = __tilemaps.get(fmt);
				var glyph = fmt.font.getGlyph(code);

				if (glyph != null && tm != null) {
					var tile = new Tile(glyph.tileID);
					tile.x = line.xs[j] - tileMinX + TILEMAP_PADDING;
					tile.y = line.ys[j] - tileMinY + TILEMAP_PADDING;
					tile.scaleX = tile.scaleY = fmt.emScale;
					tm.addTile(tile);
				}
			}
		}

		// Per-tilemap shader / color.
		for (fmt in usedFormats) {
			var tm = __tilemaps.get(fmt);
			var effectiveColor:Null<UInt> = (this.color != null) ? this.color : fmt.color;

			if (__isDF(fmt)) {
				#if !flash
				var shader:BitmapTextFieldShader = cast tm.shader;
				var fillColor:ARGB = effectiveColor == null ? 0xff000000 : effectiveColor;
				var outlineCol:ARGB = fmt.outlineColor == null ? 0x00000000 : fmt.outlineColor;
				var glowCol:ARGB = fmt.glowColor == null ? 0x00000000 : fmt.glowColor;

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
				shader.outlineWidth.value = [fmt.outlineWidth];
				shader.glowColor.value = [glowCol.r / 255, glowCol.g / 255, glowCol.b / 255, glowCol.a / 255];
				shader.glowWidth.value = [fmt.glowWidth];
				shader.weight.value = [fmt.weight];
				#end
			} else {
				if (effectiveColor != null) {
					__tempColorTransform.color = effectiveColor;
					__tempColorTransform.alphaOffset = 0;
					__tempColorTransform.alphaMultiplier = ((effectiveColor >> 24) & 0xFF) / 255;
				}
				tm.transform.colorTransform = __tempColorTransform;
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
		autoWidth = false;
		if (value != __fieldWidth) {
			__fieldWidth = value;
			__layoutDirty = true;
			__graphicsDirty = true;
			__tilemapDirty = true;
		}
		__updateScrollRect();
		#if (haxe_ver >= 4.3) return value; #end
	}

	#if !flash
	@:noCompletion private override function set_height(value:Float):Float
	#else
	#if (haxe_ver >= 4.3) override #else @:setter(height) #end private function set_height(value:Float):#if (haxe_ver >= 4.3) Float #else Void #end
	#end
	{
		autoHeight = false;
		if (value != __fieldHeight) {
			__fieldHeight = value;
			__metricsDirty = true;
			__graphicsDirty = true;
			__tilemapDirty = true;
		}
		__updateScrollRect();
		#if (haxe_ver >= 4.3) return value; #end
	}

	// ---- container setters --------------------------------------------------
	private function set_text(value:String):String {
		if (value != null && value != text) {
			text = value;
			// Flash: setting text wipes per-range formatting. Call
			// setTextFormat() afterwards to reapply.
			if (__textFormatRanges.length > 0)
				__textFormatRanges = [];
			__layoutDirty = true;
			__tilemapDirty = true;
		}
		return value;
	}

	private function set_wrap(value:BitmapTextFieldWrapMode):BitmapTextFieldWrapMode {
		if (wrap != value) {
			wrap = value;
			__layoutDirty = true;
			__tilemapDirty = true;
		}
		return wrap;
	}

	private function set_trim(value:BitmapTextFieldTrim):BitmapTextFieldTrim {
		if (trim != value) {
			trim = value;
			__metricsDirty = true;
			__graphicsDirty = true;
			__tilemapDirty = true;
		}
		return trim;
	}

	private function set_autoWidth(value:Bool):Bool {
		if (autoWidth != value) {
			autoWidth = value;
			__layoutDirty = true;
			__tilemapDirty = true;
			__updateScrollRect();
		}
		return autoWidth;
	}

	private function set_autoHeight(value:Bool):Bool {
		if (autoHeight != value) {
			autoHeight = value;
			__metricsDirty = true;
			__tilemapDirty = true;
			__updateScrollRect();
		}
		return autoHeight;
	}

	private function set_padding(value:Float):Float {
		if (value != padding) {
			padding = value;
			__layoutDirty = true;
			__tilemapDirty = true;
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
			__graphicsDirty = true;
			__tilemapDirty = true;
		}
		return value;
	}

	private function set_color(value:Null<UInt>):Null<UInt> {
		if (color != value) {
			color = value;
			__tilemapDirty = true;
		}
		return value;
	}

	private function set_justify(value:Bool):Bool {
		if (justify != value) {
			justify = value;
			__metricsDirty = true;
			__tilemapDirty = true;
		}
		return justify;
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

	private inline function get_tabWidth():Float
		return defaultTextFormat.font.spaceWidth * defaultTextFormat.numSpacesInTab * defaultTextFormat.emScale;

	private inline function get_spaceWidth():Float
		return defaultTextFormat.font.spaceWidth * defaultTextFormat.emScale;

	private inline function get_paddingAndBorder():Float {
		return padding + (borderColor != null ? borderWidth : 0);
	}

	private inline function __isDF(fmt:BitmapTextFormat):Bool {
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
		// Use the true visual bounds (which are at least as large as fieldWidth)
		bounds.setTo(0, 0, __fieldWidth, __fieldHeight);
		if (matrix != null)
			bounds.__transform(bounds, matrix);
		rect.__expand(bounds.x, bounds.y, bounds.width, bounds.height);
		Rectangle.__pool.release(bounds);
	}

	@:noCompletion override function __enterFrame(deltaTime:Int):Void {
		__updateLayout();
		__updateGraphics();
		__updateTilemap();
		super.__enterFrame(deltaTime);
	}
	#end

	public static function initialize():Void {
		if (__defaultTextFormat == null) {
			__defaultTextFormat = new BitmapTextFormat();
		}
	}
}

@:noCompletion class BitmapTextFieldLine {
	public var codes:Array<Int> = [];
	public var formats:Array<BitmapTextFormat> = [];
	public var xs:Array<Float> = [];
	public var ys:Array<Float> = [];
	public var height:Float = 0;
	public var baseline:Float = 0; // distance from line top to baseline
	public var descent:Float = 0; // distance from baseline to line bottom
	public var lineSpacing:Float = 0;
	public var align:BitmapTextFieldAlign = LEFT;
	public var wrapped:Bool = false;
	public var length(get, never):Int;

	public function new() {}

	private inline function get_length():Int
		return codes.length;

	private function __getLineMetrics(strutFormat:Null<BitmapTextFormat>):Void {
		var fallbackAbove = 0.0;
		var maxAbove = 0.0;
		var maxBelow = 0.0;
		var spacing = 0.0;
		var requestedHeight:Null<Float> = null;

		for (fmt in formats) {
			if (fmt == null || fmt.font == null)
				continue;

			var s = fmt.emScale;
			var fmtLineHeight = (fmt.lineHeight != null && fmt.lineHeight > 0) ? fmt.lineHeight : fmt.size;
			var ascent = fmt.font.getMedianVisualAscent() * s;
			var descent = fmt.font.getMedianVisualDescent() * s;
			var contentHeight = ascent + descent;
			var leading = fmtLineHeight - contentHeight;
			var above = ascent + leading / 2;
			var below = descent + leading / 2;
			var fmtFallbackAbove = fmt.font.getBase() * s;

			if (fmtFallbackAbove > fallbackAbove)
				fallbackAbove = fmtFallbackAbove;
			if (above > maxAbove)
				maxAbove = above;
			if (below > maxBelow)
				maxBelow = below;
			if (fmt.lineSpacing > spacing)
				spacing = fmt.lineSpacing;
			if (requestedHeight == null || fmtLineHeight > requestedHeight)
				requestedHeight = fmtLineHeight;
		}

		if (strutFormat != null && strutFormat.font != null) {
			var s = strutFormat.emScale;
			var fmtLineHeight = (strutFormat.lineHeight != null && strutFormat.lineHeight > 0) ? strutFormat.lineHeight : strutFormat.size;
			var ascent = strutFormat.font.getMedianVisualAscent() * s;
			var descent = strutFormat.font.getMedianVisualDescent() * s;
			var contentHeight = ascent + descent;
			var leading = fmtLineHeight - contentHeight;
			var above = ascent + leading / 2;
			var below = descent + leading / 2;
			var fmtFallbackAbove = strutFormat.font.getBase() * s;

			if (fmtFallbackAbove > fallbackAbove)
				fallbackAbove = fmtFallbackAbove;
			if (above > maxAbove)
				maxAbove = above;
			if (below > maxBelow)
				maxBelow = below;
			if (strutFormat.lineSpacing > spacing)
				spacing = strutFormat.lineSpacing;
			if (requestedHeight == null || fmtLineHeight > requestedHeight)
				requestedHeight = fmtLineHeight;
		}

		var preferredHeight = (requestedHeight != null && requestedHeight > 0) ? requestedHeight : 0;
		if (maxAbove <= 0 && maxBelow <= 0)
			maxAbove = fallbackAbove;

		var naturalHeight = maxAbove + maxBelow;
		var lineHeight = naturalHeight > preferredHeight ? naturalHeight : preferredHeight;
		if (lineHeight <= 0)
			lineHeight = fallbackAbove;
		if (lineHeight <= 0)
			lineHeight = 0;

		if (maxAbove <= 0)
			maxAbove = fallbackAbove;
		if (maxAbove < 0)
			maxAbove = 0;

		this.height = lineHeight;
		this.baseline = maxAbove;
		this.descent = lineHeight - maxAbove;
		this.lineSpacing = spacing;
	}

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
uniform vec4 glowColor;
uniform float glowWidth;

float median(vec3 rgb) {
	return max(min(rgb.r, rgb.g), min(max(rgb.r, rgb.g), rgb.b));
}
vec4 pm(vec4 c) {
	return vec4(c.rgb * c.a, c.a);
}
vec4 over(vec4 dst, vec4 src, float mask) {
	src *= mask;
	return src + dst * (1.0 - src.a);
}
	")
	@:glFragmentBody("
vec4 color = openfl_baseColor();

if (distanceFieldType != 0) {
	float sd   = median(color.rgb) - 0.5;
	float dist = sd * distanceRange;
	float w    = max(fwidth(dist), 1e-4);
	float base = 1.0 - weight;

	float halfRange = distanceRange * 0.5;
	float margin    = max(w, 1.0);
	float usable    = max(halfRange - margin, 0.0);

	float o = min(outlineWidth, usable);
	float g = min(glowWidth, max(usable - o, 0.0));

	// fade to nothing before reaching the clamped region
	float fade = smoothstep(-halfRange, -halfRange + margin, dist);
	
	// Calculate the masks
	float fillMask    = smoothstep(base - w, base + w, dist);
	float outlineMask = smoothstep(base - o - w, base - o + w, dist);
	float glowMask    = smoothstep(base - o - g - w, base - o - g + w, dist);
	
	// Layer them back-to-front
	vec4 finalColor = vec4(0.0);
	finalColor = mix(finalColor, glowColor, glowMask);
	finalColor = mix(finalColor, outlineColor, outlineMask);
	finalColor = mix(finalColor, fillColor, fillMask);
	// finalColor.a = 1.0;

	color = finalColor;
}

gl_FragColor = openfl_applyColorModifier(color);

	")
	public function new() {
		super();
	}
}
#end

/**
 * A run of characters [start, end) that share a format. Ranges are kept
 * sorted and non-overlapping by setTextFormat. The format is always a clone,
 * never the caller's original object.
 */
private class BitmapTextFormatRange {
	public var format:BitmapTextFormat;
	public var start:Int;
	public var end:Int;

	public function new(format:BitmapTextFormat, start:Int, end:Int) {
		this.format = format;
		this.start = start;
		this.end = end;
	}
}

import AppKit
import CoreText
// usage: outline <font file> <text> <weight 0 = default> → JSON-ish lines: metrics, then one SVG path per glyph with its advance
let a = CommandLine.arguments
let url = URL(fileURLWithPath: a[1]) as CFURL
guard let descs = CTFontManagerCreateFontDescriptorsFromURL(url) as? [CTFontDescriptor], var desc = descs.first else { print("no font"); exit(1) }
let wght = Double(a[3]) ?? 0
if wght > 0 {
  let wghtTag = 0x77676874 // 'wght'
  desc = CTFontDescriptorCreateCopyWithAttributes(desc, [kCTFontVariationAttribute as String: [wghtTag: wght]] as CFDictionary)
}
let size: CGFloat = 1000
let font = CTFontCreateWithFontDescriptor(desc, size, nil)
print("name", CTFontCopyFullName(font))
print("xheight", CTFontGetXHeight(font), "cap", CTFontGetCapHeight(font), "asc", CTFontGetAscent(font), "desc", CTFontGetDescent(font))
let text = a[2]
var chars = Array(text.utf16)
var glyphs = [CGGlyph](repeating: 0, count: chars.count)
CTFontGetGlyphsForCharacters(font, &chars, &glyphs, chars.count)
var advances = [CGSize](repeating: .zero, count: glyphs.count)
CTFontGetAdvancesForGlyphs(font, .horizontal, &glyphs, &advances, glyphs.count)
for (i, g) in glyphs.enumerated() {
  var d = ""
  if let p = CTFontCreatePathForGlyph(font, g, nil) {
    p.applyWithBlock { e in
      let el = e.pointee
      let pts = el.points
      func f(_ p: CGPoint) -> String { String(format: "%.1f %.1f", p.x, -p.y) }
      switch el.type {
      case .moveToPoint: d += "M" + f(pts[0])
      case .addLineToPoint: d += "L" + f(pts[0])
      case .addQuadCurveToPoint: d += "Q" + f(pts[0]) + " " + f(pts[1])
      case .addCurveToPoint: d += "C" + f(pts[0]) + " " + f(pts[1]) + " " + f(pts[2])
      case .closeSubpath: d += "Z"
      @unknown default: break
      }
    }
    let bb = p.boundingBox
    print("glyph", String(text[text.index(text.startIndex, offsetBy: i)]), String(format: "%.1f", advances[i].width), String(format: "%.1f %.1f %.1f %.1f", bb.minX, bb.minY, bb.maxX, bb.maxY))
  }
  print("path", d)
}

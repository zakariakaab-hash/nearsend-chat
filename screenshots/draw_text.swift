// Draws lines of text to transparent PNGs with Core Text, which shapes Arabic and falls back for missing letters.
// Usage: swift draw_text.swift jobs.json   (a list of {"text", "font", "size", "color": [r,g,b], "out"})
// "font" is a PostScript name, or a .ttf path. Prints, for each job, the font that drew it.
import Foundation
import CoreText
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

struct Job: Decodable { let text: String; let font: String; let size: Double; let color: [Double]; let out: String }

func makeFont(_ name: String, _ size: Double) -> CTFont {
    if name.hasSuffix(".ttf"), let d = CGDataProvider(url: URL(fileURLWithPath: name) as CFURL), let g = CGFont(d) {
        return CTFontCreateWithGraphicsFont(g, size, nil, nil)
    }
    return CTFontCreateWithName(name as CFString, size, nil)
}

let jobs = try JSONDecoder().decode([Job].self, from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])))
for j in jobs {
    let font = makeFont(j.font, j.size)
    let color = CGColor(srgbRed: j.color[0] / 255, green: j.color[1] / 255, blue: j.color[2] / 255, alpha: 1)
    let attr = NSAttributedString(string: j.text, attributes: [kCTFontAttributeName as NSAttributedString.Key: font,
                                                                kCTForegroundColorAttributeName as NSAttributedString.Key: color])
    let line = CTLineCreateWithAttributedString(attr)
    var ascent: CGFloat = 0, descent: CGFloat = 0, leading: CGFloat = 0
    let width = CTLineGetTypographicBounds(line, &ascent, &descent, &leading)
    let pad: CGFloat = 8
    let w = Int(ceil(width + pad * 2)), h = Int(ceil(ascent + descent + pad * 2))
    let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.textPosition = CGPoint(x: pad, y: pad + descent)
    CTLineDraw(line, ctx)
    let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: j.out) as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
    CGImageDestinationFinalize(dest)
    // Which font really drew the first letter (a fallback shows when the font lacks the script).
    let runs = CTLineGetGlyphRuns(line) as! [CTRun]
    let used = runs.compactMap { (CTRunGetAttributes($0) as NSDictionary)[kCTFontAttributeName] }.map { CTFontCopyPostScriptName($0 as! CTFont) as String }
    print(j.out.split(separator: "/").last!, Set(used).sorted().joined(separator: ","))
}

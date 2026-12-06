// App Preview editor: joins simulator recordings into one 886x1920 video in the screenshots' style
// (light background, headline on top, the app below with rounded corners), with a silent stereo track.
// Run: swift screenshots/preview/editor.swift <plan.json> <out.mov>
// plan.json: {"clips": [{"file": "...", "start": 0.5, "duration": 6, "line1": "NO SIGNAL.", "line2": "STILL TOGETHER."}, ...],
//             "silence": "silence.wav", "font": "Anton-Regular.ttf"}
import AVFoundation
import AppKit
import CoreText
import QuartzCore

struct Clip: Decodable { let file: String; let start: Double; let duration: Double; let line1: String; let line2: String; let caption: String }
struct Plan: Decodable { let clips: [Clip]; let silence: String; let font: String }

let args = CommandLine.arguments
let plan = try JSONDecoder().decode(Plan.self, from: Data(contentsOf: URL(fileURLWithPath: args[1])))
let out = URL(fileURLWithPath: args[2])
CTFontManagerRegisterFontsForURL(URL(fileURLWithPath: plan.font) as CFURL, .process, nil)

let W: CGFloat = 886, H: CGFloat = 1920, fps: Int32 = 30
let videoW: CGFloat = 700                       // the app recording, scaled into the lower part
let scale = videoW / 1320
let videoH = 2868 * scale
let videoX = (W - videoW) / 2, videoY: CGFloat = -120  // runs off the bottom a little, like the screenshots

let comp = AVMutableComposition()
let vTrack = comp.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid)!
let aTrack = comp.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)!
var cursor = CMTime.zero
var spans: [(CMTime, CMTime, Clip)] = []
for clip in plan.clips {
    let asset = AVURLAsset(url: URL(fileURLWithPath: clip.file))
    let src = try await asset.loadTracks(withMediaType: .video)[0]
    let range = CMTimeRange(start: CMTime(seconds: clip.start, preferredTimescale: 600),
                            duration: CMTime(seconds: clip.duration, preferredTimescale: 600))
    try vTrack.insertTimeRange(range, of: src, at: cursor)
    spans.append((cursor, range.duration, clip))
    cursor = cursor + range.duration
}
let silence = AVURLAsset(url: URL(fileURLWithPath: plan.silence))
let sTrack = try await silence.loadTracks(withMediaType: .audio)[0]
try aTrack.insertTimeRange(CMTimeRange(start: .zero, duration: cursor), of: sTrack, at: .zero)

// Each recording becomes a picture of 700 wide inside the frame.
let layerInstr = AVMutableVideoCompositionLayerInstruction(assetTrack: vTrack)
let firstSize = try await AVURLAsset(url: URL(fileURLWithPath: plan.clips[0].file)).loadTracks(withMediaType: .video)[0].load(.naturalSize)
let k = videoW / firstSize.width
// Core Image / video composition space has its origin at the top left.
layerInstr.setTransform(CGAffineTransform(scaleX: k, y: k)
    .concatenating(CGAffineTransform(translationX: videoX, y: H - (videoY + firstSize.height * k))), at: .zero)
let instr = AVMutableVideoCompositionInstruction()
instr.timeRange = CMTimeRange(start: .zero, duration: cursor)
instr.layerInstructions = [layerInstr]
instr.backgroundColor = CGColor(srgbRed: 0.929, green: 0.949, blue: 0.988, alpha: 1)

let vc = AVMutableVideoComposition()
vc.renderSize = CGSize(width: W, height: H)
vc.frameDuration = CMTime(value: 1, timescale: fps)
vc.instructions = [instr]

// Layers: the video, a rounded mask around it, and one headline per clip that fades in and out.
let parent = CALayer(); parent.frame = CGRect(x: 0, y: 0, width: W, height: H)
let videoLayer = CALayer(); videoLayer.frame = parent.frame
parent.addSublayer(videoLayer)
// rounded corners: cover the video's corners with background-coloured shapes
let bg = CGColor(srgbRed: 0.929, green: 0.949, blue: 0.988, alpha: 1)
let r: CGFloat = 64
let screenRect = CGRect(x: videoX, y: videoY, width: videoW, height: videoH)
let corners = CAShapeLayer(); corners.frame = parent.frame
let path = CGMutablePath(); path.addRect(parent.frame)
path.addRoundedRect(in: screenRect, cornerWidth: r, cornerHeight: r)
corners.path = path; corners.fillRule = .evenOdd; corners.fillColor = bg
parent.addSublayer(corners)

func textLayer(_ s: String, size: CGFloat, color: CGColor, y: CGFloat) -> CATextLayer {
    let t = CATextLayer()
    let font = NSFont(name: "Anton-Regular", size: size) ?? NSFont.systemFont(ofSize: size, weight: .black)
    t.string = NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: NSColor(cgColor: color)!])
    t.alignmentMode = .center
    t.frame = CGRect(x: 30, y: y, width: W - 60, height: size * 1.3)
    t.contentsScale = 2
    return t
}
let ink = CGColor(srgbRed: 0.055, green: 0.106, blue: 0.239, alpha: 1)
let blue = CGColor(srgbRed: 0.145, green: 0.388, blue: 0.922, alpha: 1)
for (start, dur, clip) in spans {
    let g = CALayer(); g.frame = parent.frame; g.opacity = 0
    let cap = CALayer()
    let ci = NSImage(contentsOfFile: clip.caption)!
    cap.contents = ci.cgImage(forProposedRect: nil, context: nil, hints: nil)
    cap.frame = CGRect(x: 0, y: H - 70 - 330, width: W, height: 330)   // headline drawn at 2x by PIL, same font as the screenshots
    g.addSublayer(cap)
    let a = CAKeyframeAnimation(keyPath: "opacity")
    let d = dur.seconds, f = min(0.35, d / 4)
    a.values = [0, 1, 1, 0]; a.keyTimes = [0, NSNumber(value: f / d), NSNumber(value: (d - f) / d), 1]
    a.beginTime = start.seconds == 0 ? AVCoreAnimationBeginTimeAtZero : start.seconds
    a.duration = d; a.isRemovedOnCompletion = false; a.fillMode = .both
    g.add(a, forKey: "o")
    parent.addSublayer(g)
}
vc.animationTool = AVVideoCompositionCoreAnimationTool(postProcessingAsVideoLayer: videoLayer, in: parent)

try? FileManager.default.removeItem(at: out)
let export = AVAssetExportSession(asset: comp, presetName: AVAssetExportPresetHighestQuality)!
export.videoComposition = vc
export.outputURL = out
export.outputFileType = .mov
await export.export()
if let e = export.error { print("export failed:", e); exit(1) }
print("ok", cursor.seconds, "s")

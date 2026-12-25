// Joins the Find 2.1 film recordings into one film on a Mac, with nothing to
// install (AVFoundation only): each film's title over its first two seconds.
// Usage: swift join.swift <out.mp4> <title1> <film1.mp4> [<title2> <film2.mp4> ...]
// Writes only <out.mp4>. Made for the mini, where ffmpeg is not installed.
import AVFoundation
import QuartzCore
import AppKit

let args = Array(CommandLine.arguments.dropFirst())
guard args.count >= 3, (args.count - 1) % 2 == 0 else {
    print("usage: swift join.swift <out.mp4> <title> <film.mp4> [<title> <film.mp4> ...]")
    exit(2)
}
let out = URL(fileURLWithPath: args[0])
let pairs = stride(from: 1, to: args.count, by: 2).map { (args[$0], URL(fileURLWithPath: args[$0 + 1])) }

let size = CGSize(width: 540, height: 1174)
let comp = AVMutableComposition()
guard let track = comp.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else { exit(1) }
var cursor = CMTime.zero
var titles: [(String, CMTime)] = []
var instructions: [AVMutableVideoCompositionInstruction] = []

let sem = DispatchSemaphore(value: 0)
Task {
    do {
        for (title, url) in pairs {
            let asset = AVURLAsset(url: url)
            guard let src = try await asset.loadTracks(withMediaType: .video).first else { continue }
            let duration = try await asset.load(.duration)
            let natural = try await src.load(.naturalSize)
            try track.insertTimeRange(CMTimeRange(start: .zero, duration: duration), of: src, at: cursor)
            // Fit each recording into 540 x 1174.
            let scale = min(size.width / natural.width, size.height / natural.height)
            let dx = (size.width - natural.width * scale) / 2, dy = (size.height - natural.height * scale) / 2
            let layer = AVMutableVideoCompositionLayerInstruction(assetTrack: track)
            layer.setTransform(CGAffineTransform(scaleX: scale, y: scale).concatenating(.init(translationX: dx, y: dy)), at: cursor)
            let ins = AVMutableVideoCompositionInstruction()
            ins.timeRange = CMTimeRange(start: cursor, duration: duration)
            ins.layerInstructions = [layer]
            instructions.append(ins)
            titles.append((title, cursor))
            cursor = cursor + duration
        }

        // Titles: a sun-yellow band with the film's name, for two seconds each.
        let parent = CALayer(), video = CALayer()
        parent.frame = CGRect(origin: .zero, size: size)
        video.frame = parent.frame
        parent.addSublayer(video)
        for (title, at) in titles {
            let band = CATextLayer()
            band.string = title
            band.font = NSFont.boldSystemFont(ofSize: 26)
            band.fontSize = 26
            band.alignmentMode = .center
            band.foregroundColor = CGColor(red: 0x14 / 255, green: 0x23 / 255, blue: 0x3F / 255, alpha: 1)
            band.backgroundColor = CGColor(red: 1, green: 0xC5 / 255, blue: 0x31 / 255, alpha: 1)
            band.frame = CGRect(x: 0, y: size.height - 150, width: size.width, height: 70)
            band.contentsScale = 2
            band.opacity = 0
            let show = CAKeyframeAnimation(keyPath: "opacity")
            show.values = [1, 1, 0]
            show.keyTimes = [0, 0.85, 1]
            show.duration = 2
            show.beginTime = at.seconds == 0 ? AVCoreAnimationBeginTimeAtZero : at.seconds
            show.isRemovedOnCompletion = false
            band.add(show, forKey: "show")
            parent.addSublayer(band)
        }

        let vc = AVMutableVideoComposition()
        vc.renderSize = size
        vc.frameDuration = CMTime(value: 1, timescale: 30)
        vc.instructions = instructions
        vc.animationTool = AVVideoCompositionCoreAnimationTool(postProcessingAsVideoLayer: video, in: parent)

        guard let export = AVAssetExportSession(asset: comp, presetName: AVAssetExportPresetHighestQuality) else { exit(1) }
        export.videoComposition = vc
        try? FileManager.default.removeItem(at: out)
        try await export.export(to: out, as: .mp4)
        print("wrote \(out.path), \(Int(cursor.seconds)) s")
    } catch {
        print("failed: \(error)")
        exit(1)
    }
    sem.signal()
}
sem.wait()

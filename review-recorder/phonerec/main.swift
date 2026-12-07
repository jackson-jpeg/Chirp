// phonerec: records a plugged-in iPhone's screen to a .mov on the Mac (what QuickTime's
// "New Movie Recording" with the iPhone as camera does).
//
// usage: phonerec <out.mov> [--list] [--seconds N] [--stop-file PATH]
// Records until N seconds pass, or until PATH exists, or SIGINT/SIGTERM. Prints the device used.
// Build (on the Mac): swiftc -O -o phonerec main.swift
import AVFoundation
import CoreMediaIO
import Foundation

setbuf(stdout, nil)
nonisolated(unsafe) var stopFlag = false
var args = Array(CommandLine.arguments.dropFirst())
let listOnly = args.contains("--list")
args.removeAll { $0 == "--list" }
func option(_ name: String) -> String? {
    guard let i = args.firstIndex(of: name), i + 1 < args.count else { return nil }
    let v = args[i + 1]
    args.removeSubrange(i...(i + 1))
    return v
}
let seconds = option("--seconds").flatMap(Double.init) ?? 900
let stopFile = option("--stop-file")
let out = args.first.map { URL(fileURLWithPath: $0) }

// Let iOS devices appear as capture devices (QuickTime does the same).
var prop = CMIOObjectPropertyAddress(
    mSelector: CMIOObjectPropertySelector(kCMIOHardwarePropertyAllowScreenCaptureDevices),
    mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
    mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain))
var allow: UInt32 = 1
CMIOObjectSetPropertyData(CMIOObjectID(kCMIOObjectSystemObject), &prop, 0, nil, UInt32(MemoryLayout<UInt32>.size), &allow)

func phones() -> [AVCaptureDevice] {
    AVCaptureDevice.DiscoverySession(deviceTypes: [.external], mediaType: .muxed, position: .unspecified).devices
}
var found: [AVCaptureDevice] = []
for _ in 0..<40 {   // the device shows up a moment after the property is set
    found = phones()
    if !found.isEmpty { break }
    RunLoop.current.run(until: Date().addingTimeInterval(0.25))
}
for d in found { print("device: \(d.localizedName) [\(d.modelID)] \(d.uniqueID)") }
if listOnly { exit(found.isEmpty ? 1 : 0) }
guard let device = found.first else { print("phonerec: no iPhone screen to record (plugged in, unlocked, trusted?)"); exit(1) }
guard let out else { print("usage: phonerec <out.mov> [--seconds N] [--stop-file PATH]"); exit(64) }

let session = AVCaptureSession()
do {
    let input = try AVCaptureDeviceInput(device: device)
    guard session.canAddInput(input) else { print("phonerec: cannot add \(device.localizedName)"); exit(1) }
    session.addInput(input)
} catch {
    print("phonerec: \(error)"); exit(1)
}
let output = AVCaptureMovieFileOutput()
guard session.canAddOutput(output) else { print("phonerec: cannot add movie output"); exit(1) }
session.addOutput(output)

final class Delegate: NSObject, AVCaptureFileOutputRecordingDelegate {
    var finished = false
    func fileOutput(_ o: AVCaptureFileOutput, didStartRecordingTo url: URL, from c: [AVCaptureConnection]) {
        print("recording: \(url.path)")
    }
    func fileOutput(_ o: AVCaptureFileOutput, didFinishRecordingTo url: URL, from c: [AVCaptureConnection], error: Error?) {
        if let error { print("phonerec: finished with \(error.localizedDescription)") }
        print("saved: \(url.path)")
        finished = true
    }
}
let delegate = Delegate()
try? FileManager.default.removeItem(at: out)
print("camera authorization: \(AVCaptureDevice.authorizationStatus(for: .video).rawValue) (3 = authorized)")
// Not asked yet (0): ask now, so macOS shows its Allow prompt on the Mac's screen; wait up to 2 minutes.
if AVCaptureDevice.authorizationStatus(for: .video) == .notDetermined {
    print("asking for the camera: click Allow on the Mac")
    var answered = false
    AVCaptureDevice.requestAccess(for: .video) { ok in print("camera access: \(ok)"); answered = true }
    let ask = Date().addingTimeInterval(120)
    while !answered, Date() < ask { RunLoop.current.run(until: Date().addingTimeInterval(0.2)) }
}
guard AVCaptureDevice.authorizationStatus(for: .video) == .authorized else {
    print("phonerec: no camera access. System Settings > Privacy & Security > Camera: turn on PhoneRec"); exit(1)
}
session.startRunning()
// The phone takes a moment to start sending frames; recording before that fails ("Cannot Record").
let warm = Date().addingTimeInterval(10)
while Date() < warm, !(output.connection(with: .video)?.isActive ?? false) || !session.isRunning {
    RunLoop.current.run(until: Date().addingTimeInterval(0.2))
}
RunLoop.current.run(until: Date().addingTimeInterval(1.5))
print("session running: \(session.isRunning), video connection active: \(output.connection(with: .video)?.isActive ?? false)")
output.startRecording(to: out, recordingDelegate: delegate)

signal(SIGINT) { _ in stopFlag = true }
signal(SIGTERM) { _ in stopFlag = true }
let end = Date().addingTimeInterval(seconds)
while !stopFlag, Date() < end, !(stopFile.map { FileManager.default.fileExists(atPath: $0) } ?? false) {
    RunLoop.current.run(until: Date().addingTimeInterval(0.2))
}
output.stopRecording()
let deadline = Date().addingTimeInterval(20)
while !delegate.finished, Date() < deadline { RunLoop.current.run(until: Date().addingTimeInterval(0.1)) }
session.stopRunning()
exit(delegate.finished ? 0 : 1)

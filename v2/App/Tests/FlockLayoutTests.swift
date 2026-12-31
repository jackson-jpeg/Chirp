@testable import Chirp
import SwiftUI
import Testing

/// With a full branch, no name may sit on the bird below it, on any phone.
@MainActor @Suite struct FlockLayoutTests {
    @Test(arguments: [CGSize(width: 375, height: 212), CGSize(width: 375, height: 330), CGSize(width: 390, height: 350), CGSize(width: 440, height: 410)])
    func namesNeverCoverABird(size: CGSize) {
        for (count, top) in [(3, 1), (6, 1), (8, 2)] {
            let l = FlockLayout(size: size, count: count, top: top)
            let w = l.biggest, h = w * FlockLayout.tall
            #expect(w > 34, "birds too small to see at \(size)")
            let seats = FlockLayout.seats.indices.filter { FlockLayout.seats[$0].limb <= top }
            for a in seats {
                let s = l.seat(a), name = CGRect(x: s.x - size.width * 0.135, y: s.y + FlockLayout.nameTop(crowded: true), width: size.width * 0.27, height: 23)
                #expect(name.maxY <= size.height, "a name is cut off under the scene")
                #expect(s.y - h >= -1, "a bird is cut off over the scene")
                for b in seats where b != a {
                    let t = l.seat(b), bird = CGRect(x: t.x - w / 2, y: t.y - h, width: w, height: h)
                    #expect(!name.intersects(bird), "name \(a) covers bird \(b) at \(size)")
                }
            }
        }
    }

    /// A real iPhone SE: 321 points for the branch once the button gives way, 277 with the demo strip.
    @Test func eightBirdsCanBeSeenOnTheSmallestPhone() {
        #expect(FlockLayout(size: CGSize(width: 375, height: 321), count: 8, top: 2).biggest > 70)
        #expect(FlockLayout(size: CGSize(width: 375, height: 277), count: 8, top: 2).biggest > 54)
    }

    /// At the largest text no names are drawn, and the birds take their room.
    @Test func largestTextGivesTheNamesRoomToTheBirds() {
        let size = CGSize(width: 375, height: 260), l = FlockLayout(size: size, count: 8, top: 2, named: false)
        #expect(l.biggest > FlockLayout(size: size, count: 8, top: 2).biggest * 1.25)
        for i in FlockLayout.seats.indices { #expect(l.seat(i).y - l.biggest * FlockLayout.tall >= -1, "bird \(i) is cut off") }
    }

    /// Pressed without looking: the yellow disc never goes under 88 points.
    @Test func theTalkButtonStaysBig() {
        let least = TalkButtonFace.size(screen: 543)
        #expect(least < TalkButtonFace.full)
        #expect(least * 144 / 176 >= 88)
        #expect(TalkButtonFace.size(screen: 585) == least)
        #expect(TalkButtonFace.size(screen: 665) == TalkButtonFace.full)
    }
}

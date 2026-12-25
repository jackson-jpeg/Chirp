import Foundation

/// Find (scope item 4): point to a friend.
///
/// Precision finding is Nearby Interaction between two iPhones with the UWB
/// chip. Each side needs the other's discovery token before ranging starts,
/// and with no internet the only way to swap tokens is this mesh: a `.find`
/// packet on the whisper channel (sealed pairwise, admitted only from a
/// friend, see `Admission`). The token is opaque bytes here; the app archives
/// and unarchives `NIDiscoveryToken`. The ranging itself, and the Nearby
/// Interaction permission prompt (asked when a find goes on, after a tap,
/// never at launch), live in the app. The rules of asking, accepting and
/// stopping are `FindLine` (FindLine.swift).
///
/// Without UWB on either phone, or before ranging starts, the app shows the
/// plain fallback below, which claims no more than the mesh knows. 1.0 showed
/// invented hop counts, signal bars and metres (audit section 4).
public enum Find {
    public static let maxTokenBytes = 2048

    public enum Message: Equatable, Sendable {
        /// "Here is my token; find with me?" (2.0 sends it when it opens Find.)
        case offer(token: Data)
        /// "Here is mine back": the ask was accepted on a phone that ranges.
        case answer(token: Data)
        /// Stop: closed, timed out or withdrawn.
        case stop
        /// 2.1: "find with me?" from a phone that cannot range (near or far only).
        case ask
        /// 2.1: the ask was accepted on a phone that cannot range.
        case accept
        /// 2.1: not now. `busy`: they are already finding someone else.
        case decline(busy: Bool)
        /// 2.1: within arm's reach; both phones land together.
        case landed

        public func encode() -> Data {
            switch self {
            case .offer(let t): var d = Data([1]); d.appendBigEndian(UInt16(t.count)); d.append(t); return d
            case .answer(let t): var d = Data([2]); d.appendBigEndian(UInt16(t.count)); d.append(t); return d
            case .stop: return Data([3])
            case .ask: return Data([4])
            case .accept: return Data([5])
            case .decline(let busy): return Data([6, busy ? 1 : 0])
            case .landed: return Data([7])
            }
        }

        public static func decode(_ data: Data) -> Message? {
            var r = ByteReader(data)
            guard let tag = r.u8() else { return nil }
            switch tag {
            case 3: return r.isAtEnd ? .stop : nil
            case 4: return r.isAtEnd ? .ask : nil
            case 5: return r.isAtEnd ? .accept : nil
            case 7: return r.isAtEnd ? .landed : nil
            case 6:
                guard let b = r.u8(), b <= 1, r.isAtEnd else { return nil }
                return .decline(busy: b == 1)
            case 1, 2:
                guard let n = r.u16(), n > 0, Int(n) <= maxTokenBytes,
                      let t = r.bytes(Int(n)), r.isAtEnd else { return nil }
                return tag == 1 ? .offer(token: t) : .answer(token: t)
            default:
                return nil
            }
        }
    }

    /// What the app can honestly say without a UWB fix.
    public enum Fallback: Equatable, Sendable {
        /// Heard directly in the last few seconds: within Wi-Fi or Bluetooth range.
        case inRange
        /// Heard only through a relay: further away, direction unknown.
        case throughOthers
        /// Not heard recently.
        case outOfRange(lastSeen: Date?)
    }

    public static let recent: TimeInterval = 10

    public static func fallback(for person: Roster.Person?, lastSeen: Date?, now: Date) -> Fallback {
        guard let person, now.timeIntervalSince(person.lastSeen) <= recent else {
            return .outOfRange(lastSeen: person?.lastSeen ?? lastSeen)
        }
        return person.hops == 0 ? .inRange : .throughOthers
    }
}

extension Find {
    /// A Nearby Interaction fix as the screen shows it: whole metres and a
    /// bearing in degrees from straight ahead (positive to the right). Nil
    /// until there is a distance; a fix with no angle (the friend is behind
    /// you or out of the camera's field) shows distance with no arrow turn.
    public struct Fix: Equatable, Sendable {
        public let meters: Int
        public let bearing: Double?
    }

    public static func fix(distance: Float?, horizontalAngle: Float?) -> Fix? {
        guard let distance, distance.isFinite, distance >= 0 else { return nil }
        let bearing = horizontalAngle.flatMap { $0.isFinite ? Double($0) * 180 / .pi : nil }
        return Fix(meters: Int(distance.rounded()), bearing: bearing)
    }

    /// Seconds between haptic taps: faster as they get closer, 0.15 s at
    /// 1 m or less, 1.2 s at 30 m or more.
    public static func tapInterval(meters: Int) -> TimeInterval {
        let m = Double(min(max(meters, 1), 30))
        return 0.15 + (m - 1) / 29 * (1.2 - 0.15)
    }
}

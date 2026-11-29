// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// Only completed letters can be emitted. An earlier touch blocks later letters
/// until it finishes, cancels, or the first blocked letter reaches its deadline.
struct LetterTapOrder<ID: Equatable> {
    private struct Tap {
        let id: ID
        var completedAt: TimeInterval?
    }

    let maximumWait: TimeInterval
    private var taps: [Tap] = []
    private var releasedFromOrdering: [ID] = []

    init(maximumWait: TimeInterval) {
        self.maximumWait = maximumWait
    }

    var deadline: TimeInterval? {
        taps.compactMap(\.completedAt).min().map { $0 + maximumWait }
    }

    mutating func begin(_ id: ID) {
        taps.append(Tap(id: id))
    }

    mutating func finish(_ id: ID, at time: TimeInterval) -> [ID] {
        if let index = releasedFromOrdering.firstIndex(of: id) {
            releasedFromOrdering.remove(at: index)
            return [id]
        }
        guard let index = taps.firstIndex(where: { $0.id == id && $0.completedAt == nil }) else { return [] }
        taps[index].completedAt = time
        return drain()
    }

    mutating func cancel(_ id: ID) -> [ID] {
        releasedFromOrdering.removeAll { $0 == id }
        taps.removeAll { $0.id == id && $0.completedAt == nil }
        return drain()
    }

    mutating func expire(at time: TimeInterval) -> [ID] {
        var ready: [ID] = []
        while let deadline, deadline <= time,
              let firstCompleted = taps.firstIndex(where: { $0.completedAt != nil }) {
            // Move a held touch past this burst. It can still finish independently.
            releasedFromOrdering += taps.prefix(firstCompleted).map(\.id)
            taps.removeFirst(firstCompleted)
            ready += drain()
        }
        return ready
    }

    mutating func settle() -> [ID] {
        let ready = taps.filter { $0.completedAt != nil }.map(\.id)
        taps.removeAll(keepingCapacity: true)
        releasedFromOrdering.removeAll(keepingCapacity: true)
        return ready
    }

    private mutating func drain() -> [ID] {
        let count = taps.prefix(while: { $0.completedAt != nil }).count
        let ready = taps.prefix(count).map(\.id)
        taps.removeFirst(count)
        return ready
    }
}

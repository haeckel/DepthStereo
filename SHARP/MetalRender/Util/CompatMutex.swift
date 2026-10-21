import Foundation
import os

/// A high-performance lock compatible with macOS 14.0+, matching the Synchronization.Mutex API and supporting ~Copyable.
public final class Mutex<State: ~Copyable>: @unchecked Sendable {
    private var lock = os_unfair_lock_s()
    private var state: State

    public init(_ state: consuming State) {
        self.state = state
    }

    public func withLock<R>(_ body: (inout State) throws -> R) rethrows -> R {
        os_unfair_lock_lock(&lock)
        defer { os_unfair_lock_unlock(&lock) }
        return try body(&state)
    }
}

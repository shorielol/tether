import CoreLocation
import Foundation
import Observation
import TetherCore

/// The phone's GPS for a run: live fitness-grade updates, kept going with the screen locked by a
/// background activity session while a run is live. Hands each fix to `onFix`.
@MainActor
@Observable
final class LocationRecorder {
    enum Signal: Equatable {
        case off, searching, denied
        /// Accuracy in metres of the latest fix.
        case good(Double), weak(Double)
    }

    /// Better than this (metres) reads as ready on the start screen.
    static let readyAccuracy = 15.0

    private(set) var signal: Signal = .off
    @ObservationIgnored var onFix: ((TrackPoint) -> Void)?
    @ObservationIgnored private var updates: Task<Void, Never>?
    @ObservationIgnored private var service: CLServiceSession?
    @ObservationIgnored private var background: CLBackgroundActivitySession?

    var isRunning: Bool { updates != nil }

    /// Starts listening. With `inBackground`, also holds a background session so fixes keep coming
    /// with the screen locked (the blue location pill shows).
    func start(inBackground: Bool) {
        if inBackground, background == nil { background = CLBackgroundActivitySession() }
        guard updates == nil else { return }
        service = CLServiceSession(authorization: .whenInUse)
        signal = .searching
        updates = Task { [weak self] in
            do {
                for try await update in CLLocationUpdate.liveUpdates(.fitness) {
                    guard let self, !Task.isCancelled else { return }
                    self.handle(update)
                }
            } catch {
                self?.signal = .off
            }
        }
    }

    func stop() {
        updates?.cancel()
        updates = nil
        background?.invalidate()
        background = nil
        service?.invalidate()
        service = nil
        signal = .off
    }

    private func handle(_ update: CLLocationUpdate) {
        if update.authorizationDenied || update.authorizationDeniedGlobally {
            signal = .denied
            return
        }
        guard let location = update.location, location.horizontalAccuracy >= 0 else { return }
        let accuracy = location.horizontalAccuracy
        signal = accuracy <= Self.readyAccuracy ? .good(accuracy) : .weak(accuracy)
        onFix?(TrackPoint(ts: location.timestamp.timeIntervalSince1970,
                          lat: location.coordinate.latitude, lon: location.coordinate.longitude,
                          altitude: location.verticalAccuracy >= 0 ? location.altitude : nil,
                          accuracy: accuracy, bpm: nil))
    }
}

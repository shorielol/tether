import Foundation
import StrandAnalytics

/// Tether's type guess for a found workout, layered over NOOP's `WorkoutTypeClassifier` (left untouched).
///
/// The strap only sends motion once a second, so a stride or a racket swing can't be seen; the types here
/// are the ones its gait flags (still / walking / running per step reading), heart rate and the motion's
/// overall shape can tell apart. Each rule is a plain threshold. Whatever none of them catches falls through
/// to the classifier, a weak guess stays "Workout", and anything you name teaches `WorkoutLearner`.
enum WorkoutTyper {
    /// Below this the classifier's guess is shown as a plain "Workout".
    static let confidentEnough = 0.45
    /// Share of the window that must carry a gait flag before the flags are trusted.
    static let minFlagCoverage = WorkoutTypeClassifier.minTickCoverage
    /// Share of flagged readings that must agree for the flag to settle the type.
    static let flagMajority = 0.6

    /// A walk this long, working harder than an easy stroll, is a hike.
    static let hikeMinSeconds = 45.0 * 60
    static let hikeMinHRR = 30.0

    /// Ball and court sports: running, walking and standing all mixed, with a jumpy heart rate.
    static let ballMinRun = 0.15
    static let ballMinStill = 0.15
    static let ballMinOnFoot = 0.4
    static let ballMinHRCV = 0.08
    static let ballMinHRR = 40.0

    /// Intervals: a saw-tooth heart rate that climbs near your max, in a session of an hour or less.
    static let intervalsMinHRCV = 0.10
    static let intervalsMinPeakHRR = 80.0
    static let intervalsMaxSeconds = 60.0 * 60

    /// Cardio machines (bike, rower, elliptical, treadmill holding the rails): a steady, raised heart rate
    /// with the wrist barely moving and no gait.
    static let machineMaxMotionVariance = 0.005
    static let machineMaxHRCV = 0.06
    static let machineMinHRR = 35.0
    static let machineMinStill = 0.6

    static func kind(_ f: WorkoutClassFeatures, restingHR: Int, maxHR: Int) -> Workout.Kind {
        let hrr = f.meanHRRPct ?? 0
        let flagsKnown = f.tickCoverage >= minFlagCoverage
        if flagsKnown {
            if f.runFraction >= flagMajority { return .run }
            if f.walkFraction >= flagMajority {
                return f.durationSec >= hikeMinSeconds && hrr >= hikeMinHRR ? .hike : .walk
            }
            if f.runFraction >= ballMinRun, f.stillFraction >= ballMinStill,
               f.walkFraction + f.runFraction >= ballMinOnFoot, f.hrCV >= ballMinHRCV, hrr >= ballMinHRR {
                return .ballSport
            }
        }
        let reserve = Double(maxHR - restingHR)
        let peakHRR = reserve > 0 ? Double(f.peakHR - restingHR) / reserve * 100 : 0
        if f.hrCV >= intervalsMinHRCV, peakHRR >= intervalsMinPeakHRR, f.durationSec <= intervalsMaxSeconds {
            return .intervals
        }
        // No gravity at all reads as a variance of exactly 0, which says nothing about the wrist.
        if f.motionVariance > 0, f.motionVariance < machineMaxMotionVariance, f.hrCV <= machineMaxHRCV,
           hrr >= machineMinHRR, !flagsKnown || f.stillFraction >= machineMinStill {
            return .machine
        }
        let guess = WorkoutTypeClassifier.classify(f)
        guard guess.confidence >= confidentEnough, guess.predictedClass != .ski else { return .other }
        return Workout.Kind(rawValue: guess.predictedClass.rawValue) ?? .other
    }
}

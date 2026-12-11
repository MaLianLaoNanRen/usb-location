import CoreLocation
import Foundation

nonisolated enum MainlandMapCoordinates {
    // Keep the GCJ-02 coordinate for the map marker; the device receives WGS-84.
    static func gpsCoordinate(for point: CLLocationCoordinate2D) -> CLLocationCoordinate2D {
        var estimate = point
        for _ in 0..<4 {
            let shift = mapShift(at: estimate)
            estimate.latitude = point.latitude - shift.latitude
            estimate.longitude = point.longitude - shift.longitude
        }
        return estimate
    }

    private static func mapShift(at point: CLLocationCoordinate2D) -> (latitude: Double, longitude: Double) {
        let x = point.longitude - 105
        let y = point.latitude - 35
        let waveScale = 2.0 / 3.0
        let sharedWave = waveScale * (20 * sin(6 * x * .pi) + 20 * sin(2 * x * .pi))

        let latitudeWave = waveScale * (
            20 * sin(y * .pi) + 40 * sin(y * .pi / 3)
            + 160 * sin(y * .pi / 12) + 320 * sin(y * .pi / 30)
        )
        let longitudeWave = waveScale * (
            20 * sin(x * .pi) + 40 * sin(x * .pi / 3)
            + 150 * sin(x * .pi / 12) + 300 * sin(x * .pi / 30)
        )
        let latitudeShift = -100 + 2 * x + 3 * y + 0.2 * y * y + 0.1 * x * y
            + 0.2 * sqrt(abs(x)) + sharedWave + latitudeWave
        let longitudeShift = 300 + x + 2 * y + 0.1 * x * x + 0.1 * x * y
            + 0.1 * sqrt(abs(x)) + sharedWave + longitudeWave

        let semiMajorAxis = 6_378_245.0
        let eccentricitySquared = 0.006693421622965943
        let latitudeRadians = point.latitude * .pi / 180
        let sine = sin(latitudeRadians)
        let denominator = 1 - eccentricitySquared * sine * sine
        let meridianRadius = semiMajorAxis * (1 - eccentricitySquared) / (denominator * sqrt(denominator))
        let parallelRadius = semiMajorAxis * cos(latitudeRadians) / sqrt(denominator)
        return (latitudeShift * 180 / (meridianRadius * .pi), longitudeShift * 180 / (parallelRadius * .pi))
    }
}

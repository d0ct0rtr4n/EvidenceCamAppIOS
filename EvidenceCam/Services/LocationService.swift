//
//  LocationService.swift
//  EvidenceCam
//
//  Location tracking service with optional background permission
//

import Foundation
import CoreLocation
import Combine
import os

private let logger = Logger(subsystem: "com.evidencecam.app", category: "LocationService")

class LocationService: NSObject, ObservableObject {
    // MARK: - Published Properties

    @Published var currentLocation: CLLocation?
    @Published var locationString: String = "GPS: Acquiring..."
    @Published var authorizationStatus: CLAuthorizationStatus = .notDetermined
    @Published var hasBackgroundPermission: Bool = false

    // MARK: - Properties

    private let locationManager: CLLocationManager
    private var isTracking: Bool = false

    // MARK: - Initialization

    override init() {
        locationManager = CLLocationManager()
        super.init()

        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyBest
        locationManager.distanceFilter = 10 // Update every 10 meters

        // Check initial authorization
        authorizationStatus = locationManager.authorizationStatus
        updateBackgroundPermissionStatus()
    }

    // MARK: - Permission Requests

    /// Request "When In Use" permission (safe for App Store, no scrutiny)
    func requestWhenInUsePermission() {
        if authorizationStatus == .notDetermined {
            locationManager.requestWhenInUseAuthorization()
        }
    }

    /// Request "Always" permission (requires user opt-in, will be scrutinized by App Store)
    /// Only call this when user explicitly enables background recording
    func requestAlwaysPermission() {
        // Can only request Always if When In Use is already granted
        if authorizationStatus == .authorizedWhenInUse {
            locationManager.requestAlwaysAuthorization()
        } else if authorizationStatus == .notDetermined {
            // Request When In Use first, then Always
            locationManager.requestWhenInUseAuthorization()
        }
    }

    // MARK: - Location Tracking

    func startLocationUpdates(requireBackground: Bool = false) {
        guard authorizationStatus != .denied && authorizationStatus != .restricted else {
            locationString = "GPS: Permission Denied"
            return
        }

        // Request appropriate permission if not granted
        if authorizationStatus == .notDetermined {
            if requireBackground {
                requestAlwaysPermission()
            } else {
                requestWhenInUsePermission()
            }
            return
        }

        // Warn if background required but not granted
        if requireBackground && !hasBackgroundPermission {
            logger.warning("Background location not granted. GPS may not work when app is backgrounded.")
        }

        isTracking = true
        locationString = "GPS: Acquiring..."

        // Enable background updates if we have permission
        if hasBackgroundPermission {
            locationManager.allowsBackgroundLocationUpdates = true
            locationManager.showsBackgroundLocationIndicator = true // iOS will show blue bar
        } else {
            locationManager.allowsBackgroundLocationUpdates = false
        }

        locationManager.startUpdatingLocation()
    }

    func stopLocationUpdates() {
        isTracking = false
        locationManager.stopUpdatingLocation()
        locationManager.allowsBackgroundLocationUpdates = false
        currentLocation = nil
        locationString = "GPS: Acquiring..."
    }

    // MARK: - Helpers

    private func updateBackgroundPermissionStatus() {
        hasBackgroundPermission = (authorizationStatus == .authorizedAlways)
    }

    private func updateLocationString(_ location: CLLocation) {
        let latitude = String(format: "%.6f", location.coordinate.latitude)
        let longitude = String(format: "%.6f", location.coordinate.longitude)
        locationString = "GPS: \(latitude), \(longitude)"
    }
}

// MARK: - CLLocationManagerDelegate

extension LocationService: CLLocationManagerDelegate {
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }

        currentLocation = location
        updateLocationString(location)
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        logger.error("Location error: \(error.localizedDescription, privacy: .public)")
        locationString = "GPS: Error"
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        authorizationStatus = manager.authorizationStatus
        updateBackgroundPermissionStatus()

        // If permission was just granted and we were trying to track, start now
        if isTracking && (authorizationStatus == .authorizedWhenInUse || authorizationStatus == .authorizedAlways) {
            locationManager.startUpdatingLocation()
        }
    }
}

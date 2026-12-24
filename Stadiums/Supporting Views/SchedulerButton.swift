//
//  SchedulerButton.swift
//  Stadiums
//
//  Created by Casey Henderson on 17/07/2020.
//  Copyright © 2020 Casey Henderson. All rights reserved.
//

import CoreLocation
import Combine
import UserNotifications

/// Alerts the user when they get near a stadium, if they've turned notifications on in their profile.
///
/// iOS watches for the stadiums itself, so the app doesn't need to be running and never sees the user's
/// location in the background. It can only watch about 20 places at once, so the nearest 20 are used and
/// refreshed each time the app is opened.
final class StadiumAlerts: NSObject, ObservableObject {
    enum Status: String {
        case off = "Off"
        case on = "On"
        case blocked = "Blocked. In Settings, allow Stadiums to send notifications and use your precise location."
    }

    static let maximumWatched = 20
    static let radius: CLLocationDistance = 500

    @Published private(set) var status = Status.off

    private let locationManager = CLLocationManager()
    private let center = UNUserNotificationCenter.current()
    private var isEnabled = false
    private var notificationsAllowed = false

    override init() {
        super.init()
        locationManager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        locationManager.delegate = self
        center.delegate = self
    }

    func setEnabled(_ enabled: Bool) {
        isEnabled = enabled
        refresh()
    }

    /// Asks for any permission not yet given, then watches the stadiums nearest to the user.
    func refresh() {
        guard isEnabled else {
            status = .off
            center.removePendingNotificationRequests(withIdentifiers: stadiumData.map(Self.identifier))
            return
        }
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            DispatchQueue.main.async {
                self.notificationsAllowed = granted
                self.checkLocationAccess()
            }
        }
    }

    private func checkLocationAccess() {
        guard isEnabled else { return }
        guard notificationsAllowed else {
            status = .blocked
            return
        }
        switch authorizationStatus {
        case .notDetermined:
            locationManager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            // iOS can't watch for a place if it's only allowed the approximate location.
            if #available(iOS 14.0, *), locationManager.accuracyAuthorization == .reducedAccuracy {
                status = .blocked
            } else {
                status = .on
                locationManager.requestLocation()
            }
        default:
            status = .blocked
        }
    }

    private var authorizationStatus: CLAuthorizationStatus {
        if #available(iOS 14.0, *) { return locationManager.authorizationStatus }
        return CLLocationManager.authorizationStatus()
    }

    private func watchStadiums(near location: CLLocation) {
        let requests = Self.nearestStadiums(to: location, in: stadiumData).map(Self.request)
        let watched = Set(requests.map(\.identifier))
        center.removePendingNotificationRequests(
            withIdentifiers: stadiumData.map(Self.identifier).filter { !watched.contains($0) })
        // Adding a request replaces any earlier one for the same stadium.
        requests.forEach { center.add($0) }
    }

    // MARK: - Choosing stadiums and building alerts

    static func nearestStadiums(to location: CLLocation, in stadiums: [Stadium]) -> [Stadium] {
        func distance(_ stadium: Stadium) -> CLLocationDistance {
            let place = stadium.locationCoordinate
            return location.distance(from: CLLocation(latitude: place.latitude, longitude: place.longitude))
        }
        return Array(stadiums.sorted { distance($0) < distance($1) }.prefix(maximumWatched))
    }

    static func identifier(for stadium: Stadium) -> String {
        "stadium-\(stadium.id)"
    }

    static func request(for stadium: Stadium) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = "You're near \(stadium.name)"
        content.body = "Home of \(stadium.club)\(stadium.club.hasSuffix(".") ? "" : ".") Open Stadiums to mark your visit."
        content.sound = .default

        let region = CLCircularRegion(center: stadium.locationCoordinate, radius: radius,
                                      identifier: identifier(for: stadium))
        region.notifyOnEntry = true
        region.notifyOnExit = false
        // Once each, so someone who lives by a ground isn't alerted daily. Opening the app sets it up again.
        let trigger = UNLocationNotificationTrigger(region: region, repeats: false)
        return UNNotificationRequest(identifier: identifier(for: stadium), content: content, trigger: trigger)
    }
}

extension StadiumAlerts: CLLocationManagerDelegate {
    func locationManager(_ manager: CLLocationManager, didChangeAuthorization status: CLAuthorizationStatus) {
        if notificationsAllowed { checkLocationAccess() }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard isEnabled, let location = locations.last else { return }
        watchStadiums(near: location)
    }

    /// Any stadiums already being watched stay watched.
    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        print("Couldn't get the location for stadium alerts: \(error.localizedDescription)")
    }
}

extension StadiumAlerts: UNUserNotificationCenterDelegate {
    /// Without this, iOS hides alerts while the app is open.
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        if #available(iOS 14.0, *) { completionHandler([.banner, .list, .sound]) } else { completionHandler([.alert, .sound]) }
    }
}

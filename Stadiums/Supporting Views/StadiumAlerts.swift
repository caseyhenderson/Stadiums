//
//  StadiumAlerts.swift
//  Stadiums
//
//  Created by Casey Henderson on 17/07/2020.
//  Copyright © 2020 Casey Henderson. All rights reserved.
//

import CoreLocation
import Combine
import UserNotifications

/// Alerts the user when they get near a stadium they want to visit, if they've turned notifications on in their profile.
///
/// iOS watches for the stadiums itself, so the app doesn't need to be running and never sees the user's
/// location in the background. It can only watch about 20 places at once, so the nearest 20 are used.
/// They're refreshed each time the app is opened or the user's list changes.
final class StadiumAlerts: ObservableObject {
    enum Status: String {
        case off = "Off"
        case on = "On"
        case refused = "Off. To get alerts, allow notifications and your precise location for Stadiums in Settings, then turn them on again."
    }

    static let maximumWatched = 20
    static let radius: CLLocationDistance = 500
    /// Grounds that have left the data since alerts were added. An alert set before the app was updated
    /// may still be waiting, so these are always cancelled too.
    static let departedIDs = [1007, 1016, 1018, 1054, 1081, 1094]

    @Published private(set) var status = Status.off

    /// Called when permission is refused, so the switch can be turned back off.
    var onRefused: () -> Void = {}

    /// Every stadium, so cancelling also covers those no longer on the user's list.
    private let stadiums: [Stadium]
    private var wantToVisit: [Stadium] = []
    private let scheduler: AlertScheduler
    private let location: LocationSource
    private var isEnabled = false
    private var notificationsAllowed = false

    init(stadiums: [Stadium] = stadiumData,
         scheduler: AlertScheduler = SystemAlertScheduler(),
         location: LocationSource = SystemLocationSource()) {
        self.stadiums = stadiums
        self.scheduler = scheduler
        self.location = location
        location.onAccessChange = { [weak self] in self?.checkLocationAccess() }
        location.onLocation = { [weak self] in self?.watchStadiums(near: $0) }
    }

    func setEnabled(_ enabled: Bool) {
        isEnabled = enabled
        if enabled {
            refresh()
        } else {
            notificationsAllowed = false
            cancelAll()
            // Keep the explanation on screen if this is because permission was refused.
            if status == .on { status = .off }
        }
    }

    /// Call this whenever the user's list changes.
    func setWantToVisit(_ stadiums: [Stadium]) {
        wantToVisit = stadiums
        guard isEnabled else { return }
        cancelAll(except: stadiums)
        refresh()
    }

    /// Asks for any permission not yet given, then watches the listed stadiums nearest to the user.
    func refresh() {
        guard isEnabled else { return }
        scheduler.requestPermission { [weak self] granted in
            guard let self = self, self.isEnabled else { return }
            self.notificationsAllowed = granted
            if granted { self.checkLocationAccess() } else { self.refused() }
        }
    }

    private func checkLocationAccess() {
        guard isEnabled, notificationsAllowed else { return }
        switch location.access {
        case .notAsked:
            location.requestAccess()
        case .allowed:
            status = .on
            // Doesn't wait for a location, which may never come.
            cancelAll(except: wantToVisit)
            if !wantToVisit.isEmpty { location.requestLocation() }
        case .refused:
            refused()
        }
    }

    private func refused() {
        isEnabled = false
        notificationsAllowed = false
        cancelAll()
        status = .refused
        onRefused()
    }

    private func cancelAll(except kept: [Stadium] = []) {
        let keptIDs = Set(kept.map(\.id))
        let everyID = stadiums.map(\.id) + Self.departedIDs
        scheduler.remove(identifiers: everyID.filter { !keptIDs.contains($0) }.map(Self.identifier))
    }

    private func watchStadiums(near place: CLLocation) {
        guard isEnabled else { return }
        let nearest = Self.nearestStadiums(to: place, in: wantToVisit)
        cancelAll(except: nearest)
        // Adding a request replaces any earlier one for the same stadium.
        nearest.map(Self.request).forEach(scheduler.add)
    }

    // MARK: - Choosing stadiums and building alerts

    static func nearestStadiums(to location: CLLocation, in stadiums: [Stadium]) -> [Stadium] {
        func distance(_ stadium: Stadium) -> CLLocationDistance {
            let place = stadium.locationCoordinate
            return location.distance(from: CLLocation(latitude: place.latitude, longitude: place.longitude))
        }
        return Array(stadiums.sorted { distance($0) < distance($1) }.prefix(maximumWatched))
    }

    static func identifier(for stadiumID: Int) -> String {
        "stadium-\(stadiumID)"
    }

    static func request(for stadium: Stadium) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        let sentence = "You're near \(stadium.name), home of \(stadium.club)"
        content.body = sentence.hasSuffix(".") ? sentence : sentence + "."
        content.sound = .default

        let region = CLCircularRegion(center: stadium.locationCoordinate, radius: radius,
                                      identifier: identifier(for: stadium.id))
        region.notifyOnEntry = true
        region.notifyOnExit = false
        // Once each, so someone who lives by a ground isn't alerted daily. Opening the app sets it up again.
        let trigger = UNLocationNotificationTrigger(region: region, repeats: false)
        return UNNotificationRequest(identifier: identifier(for: stadium.id), content: content, trigger: trigger)
    }
}

// MARK: - The parts of iOS this uses, kept behind protocols so tests can replace them

protocol AlertScheduler: AnyObject {
    /// Calls back on the main queue.
    func requestPermission(_ completion: @escaping (Bool) -> Void)
    func add(_ request: UNNotificationRequest)
    func remove(identifiers: [String])
}

enum LocationAccess {
    case notAsked, allowed, refused
}

protocol LocationSource: AnyObject {
    var access: LocationAccess { get }
    var onAccessChange: () -> Void { get set }
    var onLocation: (CLLocation) -> Void { get set }
    func requestAccess()
    func requestLocation()
}

final class SystemAlertScheduler: NSObject, AlertScheduler, UNUserNotificationCenterDelegate {
    private let center = UNUserNotificationCenter.current()

    override init() {
        super.init()
        center.delegate = self
    }

    func requestPermission(_ completion: @escaping (Bool) -> Void) {
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            DispatchQueue.main.async { completion(granted) }
        }
    }

    func add(_ request: UNNotificationRequest) {
        center.add(request)
    }

    func remove(identifiers: [String]) {
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
    }

    /// Without this, iOS hides alerts while the app is open.
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        if #available(iOS 14.0, *) { completionHandler([.banner, .list, .sound]) } else { completionHandler([.alert, .sound]) }
    }
}

final class SystemLocationSource: NSObject, LocationSource, CLLocationManagerDelegate {
    var onAccessChange: () -> Void = {}
    var onLocation: (CLLocation) -> Void = { _ in }
    private let manager = CLLocationManager()

    override init() {
        super.init()
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        manager.delegate = self
    }

    var access: LocationAccess {
        let status: CLAuthorizationStatus
        if #available(iOS 14.0, *) { status = manager.authorizationStatus } else { status = CLLocationManager.authorizationStatus() }
        switch status {
        case .notDetermined:
            return .notAsked
        case .authorizedWhenInUse, .authorizedAlways:
            // iOS can't watch for a place if it's only allowed the approximate location.
            if #available(iOS 14.0, *), manager.accuracyAuthorization == .reducedAccuracy { return .refused }
            return .allowed
        default:
            return .refused
        }
    }

    func requestAccess() {
        manager.requestWhenInUseAuthorization()
    }

    func requestLocation() {
        manager.requestLocation()
    }

    func locationManager(_ manager: CLLocationManager, didChangeAuthorization status: CLAuthorizationStatus) {
        onAccessChange()
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        if let location = locations.last { onLocation(location) }
    }

    /// Nothing to do: stadiums already being watched stay watched, and the next time the app opens it tries again.
    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}
}

//
//  SceneDelegate.swift
//  Stadiums
//
//  Created by Casey Henderson on 02/04/2020.
//  Copyright © 2020 Casey Henderson. All rights reserved.
//

import UIKit
import SwiftUI
import Combine

class SceneDelegate: UIResponder, UIWindowSceneDelegate {

    var window: UIWindow?
//    let firstLaunch = UserDefaults.standard.bool(forKey: "firstLaunch")
    let opener = CategoryHome()
    private let userData = UserData()
    private let stadiumAlerts = StadiumAlerts()
    private var notificationPreference: AnyCancellable?
    private var wantToVisit: AnyCancellable?
//    let firstOpener = WelcomeView()
    

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        // Use this method to optionally configure and attach the UIWindow `window` to the provided UIWindowScene `scene`.
        // If using a storyboard, the `window` property will automatically be initialized and attached to the scene.
        // This delegate does not imply the connecting scene or session are new (see `application:configurationForConnectingSceneSession` instead).

        // Use a UIHostingController as window root view controller.
        if let windowScene = scene as? UIWindowScene {
            let window = UIWindow(windowScene: windowScene)
//            if firstLaunch {
//            }
//            else {
            window.rootViewController = UIHostingController(rootView: opener.environmentObject(userData).environmentObject(stadiumAlerts))
//                UserDefaults.standard.set(true, forKey: "firstLaunch")
            // this makes sure stadium list has a user data object when run on a device/sim
            
            self.window = window
            window.makeKeyAndVisible()

            stadiumAlerts.onRefused = { [userData] in userData.profile.notificationPreference = false }
            // Runs now with the saved list, then each time it changes. This comes first, so the list is ready
            // when alerts are turned on. It uses the IDs passed in, because `userData` still has the old ones here.
            wantToVisit = userData.$wantToVisitIDs
                .map { [userData] ids in userData.stadiums.filter { ids.contains($0.id) } }
                .sink { [stadiumAlerts] in stadiumAlerts.setWantToVisit($0) }
            // Runs now with the saved choice, then each time the user changes it.
            notificationPreference = userData.$profile
                .map(\.notificationPreference)
                .removeDuplicates()
                .sink { [stadiumAlerts] in stadiumAlerts.setEnabled($0) }
        }
    }

    func sceneDidDisconnect(_ scene: UIScene) {
        // Called as the scene is being released by the system.
        // This occurs shortly after the scene enters the background, or when its session is discarded.
        // Release any resources associated with this scene that can be re-created the next time the scene connects.
        // The scene may re-connect later, as its session was not neccessarily discarded (see `application:didDiscardSceneSessions` instead).
    }

    func sceneDidBecomeActive(_ scene: UIScene) {
        // Called when the scene has moved from an inactive state to an active state.
        // Use this method to restart any tasks that were paused (or not yet started) when the scene was inactive.
    }

    func sceneWillResignActive(_ scene: UIScene) {
        // Called when the scene will move from an active state to an inactive state.
        // This may occur due to temporary interruptions (ex. an incoming phone call).
    }

    func sceneWillEnterForeground(_ scene: UIScene) {
        // The user may have travelled, or changed permissions in Settings, since the app was last open.
        stadiumAlerts.refresh()
    }

    func sceneDidEnterBackground(_ scene: UIScene) {
        // Called as the scene transitions from the foreground to the background.
        // Use this method to save data, release shared resources, and store enough scene-specific state information
        // to restore the scene back to its current state.
    }


}


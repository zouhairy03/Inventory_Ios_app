//
//  AppRouter.swift
//  inventory app
//
//  Carries a deep-link intent (e.g. "open the scanner") from the app root
//  down to the Dashboard, which owns the Quick Scan presentation.
//

import SwiftUI
import Observation

@Observable
final class AppRouter {
    /// Set by the widget's "Scan" deep link; the Dashboard reacts and resets it.
    var openScanner = false
    /// Set by Settings' "Show tutorial again"; the Dashboard starts the tour.
    var startTour = false
    /// After the tour, jump to Inventory and open "add first product".
    var goAddFirstProduct = false
    /// Which tab to switch to (ContentView observes this).
    var switchToTab: Int? = nil
}

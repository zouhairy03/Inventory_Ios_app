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
}

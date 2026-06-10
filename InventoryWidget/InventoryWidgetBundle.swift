//
//  InventoryWidgetBundle.swift
//  InventoryWidget
//
//  Created by Zouhair Youssef on 29/5/2026.
//

import WidgetKit
import SwiftUI

@main
struct InventoryWidgetBundle: WidgetBundle {
    var body: some Widget {
        InventoryWidget()
        InventoryWidgetControl()
        InventoryWidgetLiveActivity()
    }
}

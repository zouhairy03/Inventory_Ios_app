//
//  ContentView.swift
//  inventory app
//
//  Created by Zouhair Youssef on 28/5/2026.
//

import SwiftUI

struct ContentView: View {
    @State private var selection = 0
    @State private var router = AppRouter()

    var body: some View {
        TabView(selection: $selection) {
            DashboardView()
                .tabItem { Label("tab.dashboard".loc, systemImage: "square.grid.2x2.fill") }
                .tag(0)

            InventoryListView()
                .tabItem { Label("tab.inventory".loc, systemImage: "shippingbox.fill") }
                .tag(1)

            InsightsView()
                .tabItem { Label("tab.insights".loc, systemImage: "chart.pie.fill") }
                .tag(2)
        }
        .environment(router)
        .onOpenURL { url in
            // Widget deep links: inventoryapp://scan  and  inventoryapp://open
            selection = 0                      // jump to Dashboard
            if url.host == DeepLink.scan.host { // "scan"
                router.openScanner = true
            }
        }
    }
}

#Preview {
    ContentView()
        .environment(InventoryStore())
}

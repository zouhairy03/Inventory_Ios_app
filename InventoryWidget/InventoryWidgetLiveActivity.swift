//
//  InventoryWidgetLiveActivity.swift
//  InventoryWidget
//
//  Created by Zouhair Youssef on 29/5/2026.
//

import ActivityKit
import WidgetKit
import SwiftUI

struct InventoryWidgetAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        // Dynamic stateful properties about your activity go here!
        var emoji: String
    }

    // Fixed non-changing properties about your activity go here!
    var name: String
}

struct InventoryWidgetLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: InventoryWidgetAttributes.self) { context in
            // Lock screen/banner UI goes here
            VStack {
                Text("Hello \(context.state.emoji)")
            }
            .activityBackgroundTint(Color.cyan)
            .activitySystemActionForegroundColor(Color.black)

        } dynamicIsland: { context in
            DynamicIsland {
                // Expanded UI goes here.  Compose the expanded UI through
                // various regions, like leading/trailing/center/bottom
                DynamicIslandExpandedRegion(.leading) {
                    Text("Leading")
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text("Trailing")
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Text("Bottom \(context.state.emoji)")
                    // more content
                }
            } compactLeading: {
                Text("L")
            } compactTrailing: {
                Text("T \(context.state.emoji)")
            } minimal: {
                Text(context.state.emoji)
            }
            .widgetURL(URL(string: "http://www.apple.com"))
            .keylineTint(Color.red)
        }
    }
}

extension InventoryWidgetAttributes {
    fileprivate static var preview: InventoryWidgetAttributes {
        InventoryWidgetAttributes(name: "World")
    }
}

extension InventoryWidgetAttributes.ContentState {
    fileprivate static var smiley: InventoryWidgetAttributes.ContentState {
        InventoryWidgetAttributes.ContentState(emoji: "😀")
     }
     
     fileprivate static var starEyes: InventoryWidgetAttributes.ContentState {
         InventoryWidgetAttributes.ContentState(emoji: "🤩")
     }
}

#Preview("Notification", as: .content, using: InventoryWidgetAttributes.preview) {
   InventoryWidgetLiveActivity()
} contentStates: {
    InventoryWidgetAttributes.ContentState.smiley
    InventoryWidgetAttributes.ContentState.starEyes
}

//
//  GlanceWidget.swift
//  PairCommit
//
//  Created by Daiki Fujimori on 2026/11/28
//

import SwiftUI
import WidgetKit

@main
struct GlanceWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "glance", provider: GlanceProvider()) { entry in
            GlanceView(entry: entry)
                .containerBackground(.background, for: .widget)
        }
        .configurationDisplayName(Text(.widgetName))
        .description(Text(.widgetDescription))
        .supportedFamilies([.systemSmall, .systemLarge])
    }
}

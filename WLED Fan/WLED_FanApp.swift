//
//  WLED_FanApp.swift
//  WLED Fan
//
//  Created by Kyguy on 6/18/25.
//

import SwiftUI

@main
struct WLED_FanApp: App {
    var body: some Scene {
        #if targetEnvironment(macCatalyst)
        WindowGroup("WLED Fan & Light") {
            ContentView()
        }
        .defaultSize(width: 960, height: 720)
        #else
        WindowGroup("WLED Fan & Light") {
            ContentView()
        }
        #endif
    }
}

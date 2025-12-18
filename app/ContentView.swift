//
//  ContentView.swift
//  app
//
//  Created by 임지혁 on 12/16/25.
//

import SwiftUI

struct ContentView: View {
    var body: some View {
        TabView {
            HomeView()
                .tabItem {
                    Label("홈", systemImage: "house.fill")
                }

            ScanView()
                .tabItem {
                    Label("스캔", systemImage: "camera.viewfinder")
                }

            SettingsView()
                .tabItem {
                    Label("설정", systemImage: "gearshape.fill")
                }
        }
    }
}

#Preview {
    ContentView()
}

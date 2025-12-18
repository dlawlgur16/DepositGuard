//
//  SettingsView.swift
//  app
//
//  Created by 임지혁 on 12/16/25.
//

import SwiftUI

struct SettingsView: View {
    var body: some View {
        NavigationStack {
            List {
                Section("계정") {
                    HStack {
                        Image(systemName: "person.circle.fill")
                            .font(.title)
                            .foregroundStyle(.blue)
                        VStack(alignment: .leading) {
                            Text("로그인하기")
                                .font(.headline)
                            Text("데이터를 클라우드에 저장합니다")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                }

                Section("앱 정보") {
                    HStack {
                        Text("버전")
                        Spacer()
                        Text("1.0.0")
                            .foregroundStyle(.secondary)
                    }

                    HStack {
                        Text("빌드")
                        Spacer()
                        Text("1")
                            .foregroundStyle(.secondary)
                    }
                }

                Section("지원") {
                    Link(destination: URL(string: "https://example.com")!) {
                        HStack {
                            Text("도움말")
                            Spacer()
                            Image(systemName: "arrow.up.right")
                                .foregroundStyle(.secondary)
                        }
                    }

                    Link(destination: URL(string: "mailto:support@example.com")!) {
                        HStack {
                            Text("문의하기")
                            Spacer()
                            Image(systemName: "arrow.up.right")
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("설정")
        }
    }
}

#Preview {
    SettingsView()
}

//
//  HomeView.swift
//  app
//
//  Created by 임지혁 on 12/16/25.
//

import SwiftUI

struct HomeView: View {
    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                Spacer()

                Image(systemName: "house.and.flag.fill")
                    .font(.system(size: 80))
                    .foregroundStyle(.blue)

                Text("DepositGuard")
                    .font(.largeTitle)
                    .fontWeight(.bold)

                Text("보증금을 지키는 가장 확실한 방법")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                Spacer()

                VStack(spacing: 16) {
                    NavigationLink {
                        ScanView()
                    } label: {
                        HStack {
                            Image(systemName: "camera.viewfinder")
                            Text("새 스캔 시작하기")
                        }
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(.blue)
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }

                    Button {
                        // TODO: 스캔 기록 보기
                    } label: {
                        HStack {
                            Image(systemName: "clock.arrow.circlepath")
                            Text("스캔 기록 보기")
                        }
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(.gray.opacity(0.2))
                        .foregroundStyle(.primary)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 32)
            }
            .navigationTitle("홈")
        }
    }
}

#Preview {
    HomeView()
}

//
//  ScanView.swift
//  app
//
//  Created by 임지혁 on 12/16/25.
//

import SwiftUI

struct ScanView: View {
    @State private var isScanning = false
    @State private var scanCompleted = false
    @State private var cameraTrajectory: [CameraFrameMetadata] = []
    @State private var capturedFrames: [(timestamp: TimeInterval, image: UIImage)] = []
    @State private var showAnalysis = false
    @State private var showARView = false

    // 실시간 분석 결과
    @State private var realtimeDefects: [Defect] = []
    @State private var lastFoundDefect: Defect?
    @State private var showDefectAlert = false

    // USDZ 파일 URL
    @State private var latestUSDZURL: URL?

    var body: some View {
        NavigationStack {
            VStack {
                if isScanning {
                    #if targetEnvironment(simulator)
                    SimulatorFallbackView()
                    #else
                    ZStack {
                        RoomCaptureViewRepresentable(
                            isScanning: $isScanning,
                            scanCompleted: $scanCompleted,
                            onTrajectoryUpdated: { trajectory in
                                self.cameraTrajectory = trajectory
                                print("📍 Trajectory 수신: \(trajectory.count)개 프레임")
                                self.capturedFrames = VideoRecordingService.shared.getCapturedFrames()
                                // 실시간 발견된 결함 가져오기
                                self.realtimeDefects = RealtimeAnalysisService.shared.detectedDefects
                            },
                            onDefectFound: { defect in
                                // 결함 발견시 알림
                                self.lastFoundDefect = defect
                                self.realtimeDefects.append(defect)
                                self.showDefectAlert = true

                                // 햅틱 피드백
                                let generator = UINotificationFeedbackGenerator()
                                generator.notificationOccurred(.warning)
                            },
                            enableRealtimeAnalysis: true
                        )
                        .ignoresSafeArea()

                        // 상단 실시간 결함 카운터
                        VStack {
                            if !realtimeDefects.isEmpty {
                                HStack {
                                    Image(systemName: "exclamationmark.triangle.fill")
                                        .foregroundStyle(.orange)
                                    Text("\(realtimeDefects.count)개 결함 발견")
                                        .fontWeight(.semibold)
                                }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 8)
                                .background(.ultraThinMaterial)
                                .clipShape(Capsule())
                                .padding(.top, 60)
                            }

                            Spacer()

                            // 스캔 완료 버튼
                            Button {
                                isScanning = false
                                scanCompleted = true
                            } label: {
                                Text("스캔 완료")
                                    .font(.headline)
                                    .padding(.horizontal, 32)
                                    .padding(.vertical, 16)
                                    .background(.blue)
                                    .foregroundStyle(.white)
                                    .clipShape(Capsule())
                                    .shadow(radius: 4)
                            }
                            .padding(.bottom, 50)
                        }
                    }
                    .alert("결함 발견!", isPresented: $showDefectAlert) {
                        Button("확인", role: .cancel) {}
                    } message: {
                        if let defect = lastFoundDefect {
                            Text("\(defect.type.rawValue): \(defect.description)")
                        }
                    }
                    #endif
                } else if scanCompleted {
                    ScanCompletedView(
                        trajectoryCount: cameraTrajectory.count,
                        frameCount: capturedFrames.count,
                        defectCount: realtimeDefects.count,
                        onViewList: {
                            showAnalysis = true
                        },
                        onViewAR: {
                            // 최신 USDZ 파일 가져오기
                            latestUSDZURL = ScanStorageService.shared.getLatestUSDZ()
                            showARView = true
                        }
                    )
                } else {
                    ScanReadyView(isScanning: $isScanning)
                }
            }
            .navigationTitle("스캔")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showAnalysis) {
                RealtimeResultView(defects: realtimeDefects)
            }
            .fullScreenCover(isPresented: $showARView) {
                ARResultView(defects: realtimeDefects, usdzURL: latestUSDZURL)
            }
        }
    }
}

// MARK: - 시뮬레이터 폴백 뷰
struct SimulatorFallbackView: View {
    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "camera.fill.badge.ellipsis")
                .font(.system(size: 60))
                .foregroundStyle(.secondary)

            Text("카메라를 사용할 수 없습니다")
                .font(.title2)
                .fontWeight(.semibold)

            Text("실제 기기에서 테스트해주세요.\nLiDAR 센서가 필요합니다.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding()
    }
}

// MARK: - 스캔 준비 뷰
struct ScanReadyView: View {
    @Binding var isScanning: Bool

    var body: some View {
        VStack(spacing: 32) {
            Spacer()

            VStack(spacing: 16) {
                Image(systemName: "cube.transparent")
                    .font(.system(size: 80))
                    .foregroundStyle(.blue)

                Text("3D 스캔 준비")
                    .font(.title)
                    .fontWeight(.bold)

                Text("방 전체가 보이도록 카메라를 천천히 움직여주세요")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
            }

            Spacer()

            VStack(spacing: 12) {
                instructionRow(icon: "iphone.gen3", text: "기기를 세로로 잡으세요")
                instructionRow(icon: "figure.walk", text: "천천히 방을 걸어다니세요")
                instructionRow(icon: "lightbulb.fill", text: "밝은 조명에서 스캔하세요")
            }
            .padding()
            .background(.gray.opacity(0.1))
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .padding(.horizontal)

            Spacer()

            Button {
                isScanning = true
            } label: {
                Text("스캔 시작")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(.blue)
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 32)
        }
    }

    private func instructionRow(icon: String, text: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .frame(width: 24)
                .foregroundStyle(.blue)
            Text(text)
                .font(.subheadline)
            Spacer()
        }
    }
}

// MARK: - 스캔 완료 뷰
struct ScanCompletedView: View {
    var trajectoryCount: Int = 0
    var frameCount: Int = 0
    var defectCount: Int = 0
    var onViewList: () -> Void = {}
    var onViewAR: () -> Void = {}

    var body: some View {
        VStack(spacing: 24) {
            Spacer()

            Image(systemName: defectCount > 0 ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .font(.system(size: 80))
                .foregroundStyle(defectCount > 0 ? .orange : .green)

            Text("스캔 완료!")
                .font(.title)
                .fontWeight(.bold)

            if defectCount > 0 {
                Text("실시간 분석에서 \(defectCount)개 결함 발견")
                    .font(.subheadline)
                    .foregroundStyle(.orange)
            } else {
                Text("결함이 발견되지 않았습니다")
                    .font(.subheadline)
                    .foregroundStyle(.green)
            }

            VStack(spacing: 4) {
                if trajectoryCount > 0 {
                    Text("\(trajectoryCount)개 위치 데이터")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if frameCount > 0 {
                    Text("\(frameCount)개 프레임 캡처됨")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            // 버튼 영역
            VStack(spacing: 12) {
                // AR 3D 뷰어 버튼 (메인)
                Button {
                    onViewAR()
                } label: {
                    HStack {
                        Image(systemName: "arkit")
                        Text("3D AR 뷰어로 보기")
                    }
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(defectCount > 0 ? .orange : .blue)
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }

                // 리스트 보기 버튼 (서브)
                Button {
                    onViewList()
                } label: {
                    HStack {
                        Image(systemName: "list.bullet.rectangle")
                        Text("결함 목록 보기")
                    }
                    .font(.subheadline)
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
    }
}

// MARK: - 실시간 분석 결과 뷰
struct RealtimeResultView: View {
    let defects: [Defect]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                if defects.isEmpty {
                    Spacer()
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 80))
                        .foregroundStyle(.green)
                    Text("결함 없음")
                        .font(.title2)
                        .fontWeight(.bold)
                    Text("깨끗한 상태입니다")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Spacer()
                } else {
                    List {
                        Section {
                            ForEach(defects) { defect in
                                DefectRowView(defect: defect)
                            }
                        } header: {
                            Text("발견된 결함 (\(defects.count)개)")
                        }
                    }
                    .listStyle(.insetGrouped)
                }

                Button {
                    // 결함 저장
                    DefectAnalyzer.shared.saveDefects(defects)
                    dismiss()
                } label: {
                    Text("완료")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(.blue)
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 16)
            }
            .navigationTitle("분석 결과")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("닫기") {
                        dismiss()
                    }
                }
            }
        }
    }
}

#Preview {
    ScanView()
}

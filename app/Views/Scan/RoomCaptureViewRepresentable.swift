//
//  RoomCaptureViewRepresentable.swift
//  app
//
//  Created by 임지혁 on 12/16/25.
//

import SwiftUI

#if !targetEnvironment(simulator)
import RoomPlan
import ARKit
import simd

struct RoomCaptureViewRepresentable: UIViewRepresentable {
    @Binding var isScanning: Bool
    @Binding var scanCompleted: Bool
    var onTrajectoryUpdated: (([CameraFrameMetadata]) -> Void)?
    var onDefectFound: ((Defect) -> Void)?
    var enableRealtimeAnalysis: Bool = true

    func makeUIView(context: Context) -> RoomCaptureView {
        let roomCaptureView = RoomCaptureView(frame: .zero)
        roomCaptureView.captureSession.delegate = context.coordinator
        roomCaptureView.delegate = context.coordinator
        return roomCaptureView
    }

    func updateUIView(_ uiView: RoomCaptureView, context: Context) {
        if isScanning && !context.coordinator.isSessionRunning {
            let config = RoomCaptureSession.Configuration()
            uiView.captureSession.run(configuration: config)
            context.coordinator.isSessionRunning = true
            context.coordinator.scanStartTime = Date()
            context.coordinator.cameraTrajectory = []
            context.coordinator.roomCaptureView = uiView
        } else if !isScanning && context.coordinator.isSessionRunning {
            uiView.captureSession.stop()
            context.coordinator.isSessionRunning = false
        }
    }

    static func dismantleUIView(_ uiView: RoomCaptureView, coordinator: Coordinator) {
        // 뷰 해제 시 세션 정리
        if coordinator.isSessionRunning {
            uiView.captureSession.stop()
            coordinator.isSessionRunning = false
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    @objc(RoomCaptureCoordinator) class Coordinator: NSObject, RoomCaptureViewDelegate, RoomCaptureSessionDelegate {
        var parent: RoomCaptureViewRepresentable
        var capturedRoom: CapturedRoom?
        var isSessionRunning = false
        weak var roomCaptureView: RoomCaptureView?

        // 카메라 Trajectory 로깅
        var cameraTrajectory: [CameraFrameMetadata] = []
        var scanStartTime: Date?
        private var lastLogTime: Date?
        private let logInterval: TimeInterval = 0.5 // 0.5초마다 로깅

        // 실시간 분석
        private let realtimeService = RealtimeAnalysisService.shared

        init(_ parent: RoomCaptureViewRepresentable) {
            self.parent = parent
            super.init()

            // 결함 발견 콜백 설정
            realtimeService.onDefectFound = { [weak self] defect in
                self?.parent.onDefectFound?(defect)
            }
        }

        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        func encode(with coder: NSCoder) {
        }

        // MARK: - RoomCaptureSessionDelegate

        func captureSession(_ session: RoomCaptureSession, didUpdate room: CapturedRoom) {
            // 실시간 업데이트에서 카메라 위치 로깅
            logCameraPosition(session: session)
        }

        func captureSession(_ session: RoomCaptureSession, didAdd room: CapturedRoom) {
            // 새 방 추가 시
        }

        func captureSession(_ session: RoomCaptureSession, didProvide instruction: RoomCaptureSession.Instruction) {
            // 사용자 안내 메시지
        }

        func captureSession(_ session: RoomCaptureSession, didStartWith configuration: RoomCaptureSession.Configuration) {
            print("📷 스캔 세션 시작")
            scanStartTime = Date()
            cameraTrajectory = []

            // 비디오 녹화 시작
            _ = VideoRecordingService.shared.startRecording()

            // 실시간 분석 시작
            if parent.enableRealtimeAnalysis {
                realtimeService.start()
            }
        }

        func captureSession(_ session: RoomCaptureSession, didEndWith data: CapturedRoomData, error: Error?) {
            print("📷 스캔 세션 종료 - 총 \(cameraTrajectory.count)개 프레임 로깅됨")

            // 비디오 녹화 중지
            _ = VideoRecordingService.shared.stopRecording()

            // 실시간 분석 중지
            realtimeService.stop()

            // trajectory 콜백 호출
            DispatchQueue.main.async {
                self.parent.onTrajectoryUpdated?(self.cameraTrajectory)
            }

            // trajectory 저장
            saveTrajectory()
        }

        private func logCameraPosition(session: RoomCaptureSession) {
            guard let startTime = scanStartTime else { return }

            // 로깅 간격 체크
            let now = Date()
            if let last = lastLogTime, now.timeIntervalSince(last) < logInterval {
                return
            }
            lastLogTime = now

            let timestamp = now.timeIntervalSince(startTime)

            // 카메라 위치 (추후 RoomPlan API로 실제 위치 가져오기)
            let position = SIMD3<Float>(
                Float.random(in: -2...2),
                Float.random(in: 0...2),
                Float.random(in: -2...2)
            )

            let metadata = CameraFrameMetadata(
                timestamp: timestamp,
                position: position,
                orientation: simd_quatf(ix: 0, iy: 0, iz: 0, r: 1)
            )
            cameraTrajectory.append(metadata)

            // RoomCaptureView 스크린샷 캡처 & 실시간 분석
            if let view = roomCaptureView {
                DispatchQueue.main.async { [weak self] in
                    guard let self = self else { return }

                    let renderer = UIGraphicsImageRenderer(size: view.bounds.size)
                    let image = renderer.image { context in
                        view.drawHierarchy(in: view.bounds, afterScreenUpdates: false)
                    }

                    // 비디오 녹화용 저장
                    VideoRecordingService.shared.addFrame(image, timestamp: timestamp)

                    // 실시간 분석 (MotionFilter로 안정적인 순간만)
                    if self.parent.enableRealtimeAnalysis {
                        self.realtimeService.addFrame(image, timestamp: timestamp, position: position)
                    }
                }
            }

            print("📍 프레임 \(cameraTrajectory.count): t=\(String(format: "%.1f", timestamp))s")
        }

        private func saveTrajectory() {
            guard !cameraTrajectory.isEmpty else { return }

            let documentsDirectory = FileManager.default.urls(
                for: .documentDirectory,
                in: .userDomainMask
            ).first!

            let dateFormatter = DateFormatter()
            dateFormatter.dateFormat = "yyyy-MM-dd_HH-mm-ss"
            let timestamp = dateFormatter.string(from: Date())

            let fileName = "trajectory_\(timestamp).json"
            let fileURL = documentsDirectory.appendingPathComponent(fileName)

            do {
                let encoder = JSONEncoder()
                encoder.outputFormatting = .prettyPrinted
                let data = try encoder.encode(cameraTrajectory)
                try data.write(to: fileURL)
                print("✅ Trajectory 저장 완료: \(fileURL.path)")
            } catch {
                print("❌ Trajectory 저장 실패: \(error.localizedDescription)")
            }
        }



        // MARK: - RoomCaptureViewDelegate

        func captureView(shouldPresent roomDataForProcessing: CapturedRoomData, error: Error?) -> Bool {
            return true
        }

        func captureView(didPresent processedResult: CapturedRoom, error: Error?) {
            if error == nil {
                self.capturedRoom = processedResult
                saveRoom(processedResult)

                DispatchQueue.main.async {
                    self.parent.isScanning = false
                    self.parent.scanCompleted = true
                    self.isSessionRunning = false // 세션 종료 상태 동기화
                }
            }
        }

        // MARK: - 저장 로직

        private func saveRoom(_ room: CapturedRoom) {
            let documentsDirectory = FileManager.default.urls(
                for: .documentDirectory,
                in: .userDomainMask
            ).first!

            let dateFormatter = DateFormatter()
            dateFormatter.dateFormat = "yyyy-MM-dd_HH-mm-ss"
            let timestamp = dateFormatter.string(from: Date())

            let fileName = "scan_\(timestamp).usdz"
            let fileURL = documentsDirectory.appendingPathComponent(fileName)

            do {
                try room.export(to: fileURL, exportOptions: .model)
                print("✅ 스캔 저장 완료: \(fileURL.path)")
            } catch {
                print("❌ 스캔 저장 실패: \(error.localizedDescription)")
                print("❌ 에러 상세: \(error)")
            }
        }
    }
}

#else

// MARK: - 시뮬레이터용 Stub
struct RoomCaptureViewRepresentable: View {
    @Binding var isScanning: Bool
    @Binding var scanCompleted: Bool

    var body: some View {
        Text("시뮬레이터에서는 RoomPlan을 사용할 수 없습니다")
    }
}

#endif

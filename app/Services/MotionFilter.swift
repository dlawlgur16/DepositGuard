//
//  MotionFilter.swift
//  app
//
//  Created by 임지혁 on 12/18/25.
//

import Foundation
import CoreMotion

/// 디바이스 움직임을 감지하여 안정적인 캡처 타이밍을 판단
class MotionFilter {
    static let shared = MotionFilter()

    private let motionManager = CMMotionManager()
    private var isRunning = false

    // 임계값 설정
    private let rotationThreshold: Double = 0.8  // 회전 속도 임계값
    private let gravityThreshold: Double = 0.85  // 각도 임계값 (바닥/천장 감지)

    private init() {}

    /// 모션 감지 시작
    func start() {
        guard !isRunning else { return }

        motionManager.deviceMotionUpdateInterval = 0.1  // 100ms 간격
        motionManager.startDeviceMotionUpdates()
        isRunning = true
        print("📱 MotionFilter 시작")
    }

    /// 모션 감지 중지
    func stop() {
        motionManager.stopDeviceMotionUpdates()
        isRunning = false
        print("📱 MotionFilter 중지")
    }

    /// 지금 캡처해도 되는 안정적인 순간인가?
    func isStableEnoughForCapture() -> Bool {
        guard let data = motionManager.deviceMotion else {
            return true  // 모션 데이터 없으면 일단 캡처 허용
        }

        // 1. 흔들림 체크 (회전 속도)
        let rotationSpeed = abs(data.rotationRate.x) + abs(data.rotationRate.y) + abs(data.rotationRate.z)
        if rotationSpeed > rotationThreshold {
            return false  // 너무 흔들림
        }

        // 2. 각도 체크 (폰이 바닥/천장을 향하면 스킵)
        let gravityZ = abs(data.gravity.z)
        if gravityZ > gravityThreshold {
            return false  // 부적절한 각도
        }

        return true  // 안정적인 상태
    }

    /// 현재 디바이스 방향 정보 (3D 위치 계산용)
    func getCurrentOrientation() -> (pitch: Double, roll: Double, yaw: Double)? {
        guard let attitude = motionManager.deviceMotion?.attitude else {
            return nil
        }
        return (pitch: attitude.pitch, roll: attitude.roll, yaw: attitude.yaw)
    }

    /// 상세 로그와 함께 안정성 체크
    func isStableWithLog() -> (isStable: Bool, reason: String?) {
        guard let data = motionManager.deviceMotion else {
            return (true, nil)
        }

        let rotationSpeed = abs(data.rotationRate.x) + abs(data.rotationRate.y) + abs(data.rotationRate.z)
        if rotationSpeed > rotationThreshold {
            return (false, "흔들림 (속도: \(String(format: "%.2f", rotationSpeed)))")
        }

        let gravityZ = abs(data.gravity.z)
        if gravityZ > gravityThreshold {
            return (false, "부적절한 각도 (바닥/천장)")
        }

        return (true, nil)
    }
}

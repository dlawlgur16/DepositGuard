//
//  RealtimeAnalysisService.swift
//  app
//
//  Created by 임지혁 on 12/18/25.
//

import Foundation
import UIKit
import simd

/// 실시간 결함 분석 서비스 (스캔 중 바로 분석)
class RealtimeAnalysisService {
    static let shared = RealtimeAnalysisService()

    private let aiService = AIAnalysisService.shared
    private let motionFilter = MotionFilter.shared

    // 분석 상태
    private var isAnalyzing = false
    private var analysisQueue: [(image: UIImage, timestamp: TimeInterval, position: SIMD3<Float>)] = []
    private var lastAnalysisTime: TimeInterval = 0
    private let analysisInterval: TimeInterval = 3.0  // 최소 3초 간격으로 분석

    // 발견된 결함
    private(set) var detectedDefects: [Defect] = []

    // 콜백
    var onDefectFound: ((Defect) -> Void)?
    var onAnalysisStarted: (() -> Void)?
    var onAnalysisCompleted: ((Bool) -> Void)?  // hasDefect

    private init() {}

    /// 서비스 시작
    func start() {
        motionFilter.start()
        detectedDefects = []
        analysisQueue = []
        lastAnalysisTime = 0
        print("🔍 RealtimeAnalysisService 시작")
    }

    /// 서비스 중지
    func stop() {
        motionFilter.stop()
        print("🔍 RealtimeAnalysisService 중지 - 총 \(detectedDefects.count)개 결함 발견")
    }

    /// 프레임 추가 (안정적인 순간에만 분석 큐에 추가)
    func addFrame(_ image: UIImage, timestamp: TimeInterval, position: SIMD3<Float>) {
        // 1. 모션 필터로 안정성 체크
        let stability = motionFilter.isStableWithLog()
        guard stability.isStable else {
            if let reason = stability.reason {
                print("⏭️ 프레임 스킵: \(reason)")
            }
            return
        }

        // 2. 분석 간격 체크
        if timestamp - lastAnalysisTime < analysisInterval {
            return  // 너무 빈번한 분석 방지
        }

        // 3. 이미 분석 중이면 큐에 추가
        if isAnalyzing {
            // 큐가 너무 커지지 않도록 제한
            if analysisQueue.count < 3 {
                analysisQueue.append((image: image, timestamp: timestamp, position: position))
                print("📥 분석 큐 추가 (대기: \(analysisQueue.count))")
            }
            return
        }

        // 4. 바로 분석 시작
        lastAnalysisTime = timestamp
        analyzeFrame(image: image, timestamp: timestamp, position: position)
    }

    /// 단일 프레임 분석
    private func analyzeFrame(image: UIImage, timestamp: TimeInterval, position: SIMD3<Float>) {
        isAnalyzing = true
        onAnalysisStarted?()

        Task {
            do {
                print("🔍 실시간 분석 시작 (t=\(String(format: "%.1f", timestamp))s)")

                let result = try await aiService.analyzeImage(image)

                await MainActor.run {
                    if result.hasDefect {
                        for detected in result.defects {
                            let defect = Defect(
                                timestamp: timestamp,
                                position: position,
                                type: mapDefectType(detected.type),
                                severity: mapSeverity(detected.severity),
                                description: detected.description,
                                confidence: Float(detected.confidence),
                                imageData: image.jpegData(compressionQuality: 0.7)
                            )
                            detectedDefects.append(defect)
                            onDefectFound?(defect)
                            print("🔴 결함 발견! \(defect.type.rawValue): \(defect.description)")
                        }
                    } else {
                        print("✅ 결함 없음")
                    }

                    onAnalysisCompleted?(result.hasDefect)
                    isAnalyzing = false

                    // 큐에 대기 중인 프레임 처리
                    processQueue()
                }
            } catch {
                await MainActor.run {
                    print("⚠️ 분석 실패: \(error.localizedDescription)")
                    isAnalyzing = false
                    onAnalysisCompleted?(false)
                    processQueue()
                }
            }
        }
    }

    /// 대기 큐 처리
    private func processQueue() {
        guard !analysisQueue.isEmpty else { return }

        let next = analysisQueue.removeFirst()
        analyzeFrame(image: next.image, timestamp: next.timestamp, position: next.position)
    }

    /// 수동 분석 요청 (사용자가 버튼으로 특정 위치 분석)
    func requestAnalysis(image: UIImage, timestamp: TimeInterval, position: SIMD3<Float>) {
        // 모션 필터 무시하고 바로 분석
        if isAnalyzing {
            analysisQueue.insert((image: image, timestamp: timestamp, position: position), at: 0)  // 우선순위 높게
            print("📥 수동 분석 요청 - 큐 앞에 추가")
        } else {
            lastAnalysisTime = timestamp
            analyzeFrame(image: image, timestamp: timestamp, position: position)
        }
    }

    /// 결함 목록 초기화
    func clearDefects() {
        detectedDefects = []
    }

    // MARK: - Helpers

    private func mapDefectType(_ type: String) -> DefectType {
        switch type.lowercased() {
        case "scratch", "긁힘": return .scratch
        case "hole", "구멍": return .hole
        case "crack", "균열": return .crack
        case "mold", "곰팡이": return .mold
        case "stain", "얼룩": return .stain
        case "damage", "파손", "breakage": return .damage
        default: return .other
        }
    }

    private func mapSeverity(_ severity: String) -> DefectSeverity {
        switch severity.lowercased() {
        case "minor", "경미": return .minor
        case "moderate", "보통": return .moderate
        case "severe", "심각": return .severe
        default: return .moderate
        }
    }
}

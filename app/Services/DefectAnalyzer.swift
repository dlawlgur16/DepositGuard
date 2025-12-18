//
//  DefectAnalyzer.swift
//  app
//
//  Created by 임지혁 on 12/17/25.
//

import Foundation
import UIKit
import simd

/// 결함 분석 및 핀 배치를 관리하는 서비스
class DefectAnalyzer {
    static let shared = DefectAnalyzer()

    private let aiService = AIAnalysisService.shared

    private init() {}

    /// 비디오 기반 분석 (1번의 API 호출로 전체 분석) - 권장
    func analyzeWithVideo(
        frames: [(timestamp: TimeInterval, image: UIImage)],
        trajectory: [CameraFrameMetadata],
        progressHandler: ((String) -> Void)? = nil
    ) async -> [Defect] {
        var detectedDefects: [Defect] = []

        // 1. 프레임들을 비디오로 변환
        progressHandler?("비디오 생성 중...")
        print("🎬 프레임을 비디오로 변환 시작...")

        guard let videoURL = await VideoRecordingService.shared.createVideoFromFrames() else {
            print("❌ 비디오 생성 실패")
            progressHandler?("비디오 생성 실패")
            return []
        }

        // 2. 비디오 분석 (1번의 API 호출)
        progressHandler?("AI 분석 중...")
        print("🤖 Gemini 비디오 분석 시작...")

        do {
            let result = try await aiService.analyzeVideo(videoURL)

            if result.hasDefect {
                for detected in result.defects {
                    // 타임스탬프 기반으로 위치 및 이미지 매칭
                    let defectTimestamp = detected.timestampSeconds ?? 0
                    let videoTimestamp = defectTimestamp * 0.5  // 2fps 비디오이므로 0.5초/프레임

                    let position = findNearestPosition(for: videoTimestamp, in: trajectory)
                    let imageData = findNearestFrame(for: videoTimestamp, in: frames)?.jpegData(compressionQuality: 0.5)

                    let defect = Defect(
                        timestamp: videoTimestamp,
                        position: position,
                        type: mapDefectType(detected.type),
                        severity: mapSeverity(detected.severity),
                        description: detected.description,
                        confidence: Float(detected.confidence),
                        imageData: imageData
                    )
                    detectedDefects.append(defect)
                    print("🔴 결함 발견: \(defect.type.rawValue) - \(defect.description)")
                }
            }

            print("✅ 비디오 분석 완료: \(detectedDefects.count)개 결함 발견")

            // 3. 비디오 파일 정리
            try? FileManager.default.removeItem(at: videoURL)

        } catch {
            print("❌ 비디오 분석 실패: \(error.localizedDescription)")
            progressHandler?("분석 실패: \(error.localizedDescription)")
        }

        return detectedDefects
    }

    /// 타임스탬프에 가장 가까운 프레임 이미지 찾기
    private func findNearestFrame(
        for timestamp: TimeInterval,
        in frames: [(timestamp: TimeInterval, image: UIImage)]
    ) -> UIImage? {
        guard !frames.isEmpty else { return nil }

        var nearest = frames[0]
        var minDiff = abs(frames[0].timestamp - timestamp)

        for frame in frames {
            let diff = abs(frame.timestamp - timestamp)
            if diff < minDiff {
                minDiff = diff
                nearest = frame
            }
        }

        return nearest.image
    }

    /// 프레임 배열을 분석 (폴백용 - 개별 이미지 분석)
    func analyzeFrames(
        _ frames: [(timestamp: TimeInterval, image: UIImage)],
        trajectory: [CameraFrameMetadata],
        progressHandler: ((Int, Int) -> Void)? = nil
    ) async -> [Defect] {
        // 비디오 방식 사용
        return await analyzeWithVideo(
            frames: frames,
            trajectory: trajectory,
            progressHandler: { _ in }
        )
    }

    /// 프레임을 균등하게 샘플링
    private func sampleFrames(
        _ frames: [(timestamp: TimeInterval, image: UIImage)],
        maxCount: Int
    ) -> [(timestamp: TimeInterval, image: UIImage)] {
        guard frames.count > maxCount else { return frames }

        var sampled: [(timestamp: TimeInterval, image: UIImage)] = []
        let step = Double(frames.count) / Double(maxCount)

        for i in 0..<maxCount {
            let index = Int(Double(i) * step)
            if index < frames.count {
                sampled.append(frames[index])
            }
        }

        return sampled
    }

    /// AI 응답의 defect type을 앱의 DefectType으로 매핑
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

    /// AI 응답의 severity를 앱의 DefectSeverity로 매핑
    private func mapSeverity(_ severity: String) -> DefectSeverity {
        switch severity.lowercased() {
        case "minor", "경미": return .minor
        case "moderate", "보통": return .moderate
        case "severe", "심각": return .severe
        default: return .moderate
        }
    }

    /// 타임스탬프에 가장 가까운 카메라 위치 찾기
    private func findNearestPosition(
        for timestamp: TimeInterval,
        in trajectory: [CameraFrameMetadata]
    ) -> SIMD3<Float> {
        guard !trajectory.isEmpty else {
            return SIMD3<Float>(0, 0, 0)
        }

        var nearestMetadata = trajectory[0]
        var minDiff = abs(trajectory[0].timestamp - timestamp)

        for metadata in trajectory {
            let diff = abs(metadata.timestamp - timestamp)
            if diff < minDiff {
                minDiff = diff
                nearestMetadata = metadata
            }
        }

        return nearestMetadata.position
    }

    /// 결함 목록을 JSON으로 저장
    func saveDefects(_ defects: [Defect]) {
        guard !defects.isEmpty else { return }

        let documentsDirectory = FileManager.default.urls(
            for: .documentDirectory,
            in: .userDomainMask
        ).first!

        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        let timestamp = dateFormatter.string(from: Date())

        let fileName = "defects_\(timestamp).json"
        let fileURL = documentsDirectory.appendingPathComponent(fileName)

        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = .prettyPrinted
            let data = try encoder.encode(defects)
            try data.write(to: fileURL)
            print("✅ 결함 데이터 저장 완료: \(fileURL.path)")
        } catch {
            print("❌ 결함 데이터 저장 실패: \(error.localizedDescription)")
        }
    }
}

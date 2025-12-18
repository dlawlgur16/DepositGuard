//
//  AIAnalysisService.swift
//  app
//
//  Created by 임지혁 on 12/16/25.
//

import Foundation
import UIKit
import GoogleGenerativeAI

/// Gemini AI를 사용한 결함 분석 서비스
class AIAnalysisService {
    static let shared = AIAnalysisService()

    private let model: GenerativeModel

    private init() {
        let apiKey = Self.loadAPIKey()
        model = GenerativeModel(name: "gemini-2.0-flash", apiKey: apiKey)
    }

    private static func loadAPIKey() -> String {
        guard let path = Bundle.main.path(forResource: "Secrets", ofType: "plist"),
              let dict = NSDictionary(contentsOfFile: path),
              let key = dict["GEMINI_API_KEY"] as? String else {
            fatalError("Secrets.plist에서 GEMINI_API_KEY를 찾을 수 없습니다")
        }
        return key
    }

    /// 비디오 파일에서 결함 분석 (1번의 API 호출로 전체 분석)
    func analyzeVideo(_ videoURL: URL) async throws -> VideoAnalysisResult {
        print("🎬 비디오 분석 시작: \(videoURL.lastPathComponent)")

        let videoData = try Data(contentsOf: videoURL)
        print("📦 비디오 크기: \(videoData.count / 1024 / 1024)MB")

        let prompt = """
        You are analyzing a room scan video for a rental deposit inspection app.
        Carefully examine the entire video for any physical damage or defects on walls, floors, ceilings, doors, and fixtures.

        Look for:
        - Scratches, scuffs, or marks
        - Holes or dents
        - Cracks in walls or ceiling
        - Mold or water damage
        - Stains or discoloration
        - Broken or damaged fixtures

        For each defect found, note the approximate timestamp in the video where it appears.

        Respond ONLY with valid JSON in this exact format:
        {"hasDefect": false, "defects": []}

        If defects found:
        {"hasDefect": true, "defects": [
            {"type": "scratch", "severity": "minor", "description": "small scratch on wall near door", "confidence": 0.8, "timestampSeconds": 5.0},
            {"type": "stain", "severity": "moderate", "description": "water stain on ceiling", "confidence": 0.9, "timestampSeconds": 12.0}
        ]}

        Types: scratch, hole, crack, mold, stain, damage, other
        Severity: minor, moderate, severe
        """

        let response = try await model.generateContent(
            prompt,
            ModelContent.Part.data(mimetype: "video/mp4", videoData)
        )

        guard let text = response.text else {
            print("❌ AI 응답 없음")
            throw AIAnalysisError.noResponse
        }

        print("🤖 AI 비디오 분석 응답: \(text)")
        return try parseVideoResponse(text)
    }

    /// 이미지에서 결함 분석 (단일 이미지용, 폴백)
    func analyzeImage(_ image: UIImage) async throws -> DefectAnalysisResult {
        let prompt = """
        Analyze this image for physical damage (scratches, holes, cracks, mold, stains, breakage).

        Respond ONLY with valid JSON in this exact format:
        {"hasDefect": false, "defects": []}

        If defects found:
        {"hasDefect": true, "defects": [{"type": "scratch", "severity": "minor", "description": "small scratch on wall", "confidence": 0.8}]}

        Types: scratch, hole, crack, mold, stain, damage, other
        Severity: minor, moderate, severe
        """

        let response = try await model.generateContent(prompt, image)

        guard let text = response.text else {
            print("❌ AI 응답 없음")
            throw AIAnalysisError.noResponse
        }

        print("🤖 AI 응답: \(text)")
        return try parseResponse(text)
    }

    private func parseVideoResponse(_ text: String) throws -> VideoAnalysisResult {
        let jsonString = extractJSON(from: text)
        print("📋 추출된 JSON: \(jsonString)")

        guard let data = jsonString.data(using: .utf8) else {
            print("❌ JSON을 Data로 변환 실패")
            throw AIAnalysisError.parseError
        }

        do {
            let decoder = JSONDecoder()
            let result = try decoder.decode(VideoAnalysisResult.self, from: data)
            print("✅ 비디오 분석 파싱 성공: hasDefect=\(result.hasDefect), defects=\(result.defects.count)개")
            return result
        } catch {
            print("❌ JSON 파싱 에러: \(error)")
            return VideoAnalysisResult(hasDefect: false, defects: [])
        }
    }

    private func parseResponse(_ text: String) throws -> DefectAnalysisResult {
        // JSON 부분만 추출
        let jsonString = extractJSON(from: text)
        print("📋 추출된 JSON: \(jsonString)")

        guard let data = jsonString.data(using: .utf8) else {
            print("❌ JSON을 Data로 변환 실패")
            throw AIAnalysisError.parseError
        }

        do {
            let decoder = JSONDecoder()
            let result = try decoder.decode(DefectAnalysisResult.self, from: data)
            print("✅ 파싱 성공: hasDefect=\(result.hasDefect), defects=\(result.defects.count)개")
            return result
        } catch {
            print("❌ JSON 파싱 에러: \(error)")
            // 파싱 실패시 기본값 반환
            return DefectAnalysisResult(hasDefect: false, defects: [])
        }
    }

    private func extractJSON(from text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)

        // 이미 순수 JSON인 경우
        if trimmed.hasPrefix("{") && trimmed.hasSuffix("}") {
            return trimmed
        }

        // ```json ... ``` 블록 내부 추출
        if let jsonStart = trimmed.range(of: "```json"),
           let jsonEnd = trimmed.range(of: "```", range: jsonStart.upperBound..<trimmed.endIndex) {
            let jsonContent = String(trimmed[jsonStart.upperBound..<jsonEnd.lowerBound])
            return jsonContent.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        // { ... } 블록 추출
        if let start = trimmed.firstIndex(of: "{"),
           let end = trimmed.lastIndex(of: "}") {
            return String(trimmed[start...end])
        }

        return trimmed
    }
}

// MARK: - 응답 모델

struct DefectAnalysisResult: Codable {
    let hasDefect: Bool
    let defects: [DetectedDefect]
}

struct VideoAnalysisResult: Codable {
    let hasDefect: Bool
    let defects: [VideoDetectedDefect]
}

struct DetectedDefect: Codable {
    let type: String
    let severity: String
    let description: String
    let confidence: Double
}

struct VideoDetectedDefect: Codable {
    let type: String
    let severity: String
    let description: String
    let confidence: Double
    let timestampSeconds: Double?  // 비디오에서 발견된 시간 (초)
}

// MARK: - 에러

enum AIAnalysisError: Error, LocalizedError {
    case invalidImage
    case noResponse
    case parseError

    var errorDescription: String? {
        switch self {
        case .invalidImage: return "이미지를 처리할 수 없습니다"
        case .noResponse: return "AI 응답이 없습니다"
        case .parseError: return "응답을 파싱할 수 없습니다"
        }
    }
}

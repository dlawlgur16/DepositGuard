//
//  Defect.swift
//  app
//
//  Created by 임지혁 on 12/16/25.
//

import Foundation
import simd

/// 결함 정보 모델
struct Defect: Codable, Identifiable {
    let id: UUID
    let timestamp: TimeInterval
    let positionArray: [Float]  // SIMD3<Float>를 배열로 저장
    let type: DefectType
    let severity: DefectSeverity
    let description: String
    let confidence: Float
    let imageData: Data?

    init(
        timestamp: TimeInterval,
        position: SIMD3<Float>,
        type: DefectType,
        severity: DefectSeverity,
        description: String,
        confidence: Float,
        imageData: Data? = nil
    ) {
        self.id = UUID()
        self.timestamp = timestamp
        self.positionArray = [position.x, position.y, position.z]
        self.type = type
        self.severity = severity
        self.description = description
        self.confidence = confidence
        self.imageData = imageData
    }

    var position: SIMD3<Float> {
        SIMD3<Float>(positionArray[0], positionArray[1], positionArray[2])
    }
}

enum DefectType: String, Codable, CaseIterable {
    case scratch = "긁힘"
    case hole = "구멍"
    case crack = "균열"
    case mold = "곰팡이"
    case stain = "얼룩"
    case damage = "파손"
    case other = "기타"
}

enum DefectSeverity: String, Codable, CaseIterable {
    case minor = "경미"
    case moderate = "보통"
    case severe = "심각"
}

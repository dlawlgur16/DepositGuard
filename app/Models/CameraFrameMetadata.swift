//
//  CameraFrameMetadata.swift
//  app
//
//  Created by 임지혁 on 12/16/25.
//

import Foundation
import simd

/// 카메라 프레임 메타데이터 - 비디오 프레임과 3D 위치를 동기화
struct CameraFrameMetadata: Codable, Identifiable {
    let id: UUID
    let timestamp: TimeInterval        // 비디오 시작 기준 시간 (초)
    let positionArray: [Float]         // 카메라 3D 위치 (x, y, z)를 배열로 저장
    let orientationArray: [Float]      // 카메라 방향 (quaternion을 배열로 저장)

    init(timestamp: TimeInterval, position: SIMD3<Float>, orientation: simd_quatf) {
        self.id = UUID()
        self.timestamp = timestamp
        self.positionArray = [position.x, position.y, position.z]
        self.orientationArray = [orientation.vector.x, orientation.vector.y, orientation.vector.z, orientation.vector.w]
    }

    var position: SIMD3<Float> {
        SIMD3<Float>(positionArray[0], positionArray[1], positionArray[2])
    }

    var orientation: simd_quatf {
        simd_quatf(vector: SIMD4<Float>(orientationArray[0], orientationArray[1], orientationArray[2], orientationArray[3]))
    }
}

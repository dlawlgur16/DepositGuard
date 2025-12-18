//
//  VideoRecordingService.swift
//  app
//
//  Created by 임지혁 on 12/17/25.
//

import Foundation
import AVFoundation
import UIKit

/// 스캔 중 비디오 녹화 서비스
class VideoRecordingService: NSObject {
    static let shared = VideoRecordingService()

    private var assetWriter: AVAssetWriter?
    private var videoInput: AVAssetWriterInput?
    private var pixelBufferAdaptor: AVAssetWriterInputPixelBufferAdaptor?

    private var isRecording = false
    private var startTime: CMTime?
    private var currentVideoURL: URL?

    // 프레임 추출용
    private var capturedFrames: [(timestamp: TimeInterval, image: UIImage)] = []
    private let frameInterval: TimeInterval = 1.0 // 1초마다 프레임 저장
    private var lastFrameTime: TimeInterval = 0

    private override init() {
        super.init()
    }

    /// 녹화 시작
    func startRecording() -> URL? {
        guard !isRecording else { return currentVideoURL }

        let documentsDirectory = FileManager.default.urls(
            for: .documentDirectory,
            in: .userDomainMask
        ).first!

        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        let timestamp = dateFormatter.string(from: Date())

        let fileName = "scan_video_\(timestamp).mp4"
        let fileURL = documentsDirectory.appendingPathComponent(fileName)

        // 기존 파일 삭제
        try? FileManager.default.removeItem(at: fileURL)

        currentVideoURL = fileURL
        capturedFrames = []
        lastFrameTime = 0

        isRecording = true
        print("🎬 비디오 녹화 준비: \(fileURL.path)")

        return fileURL
    }

    /// 프레임 추가 (UIImage 직접 전달)
    func addFrame(_ image: UIImage, timestamp: TimeInterval) {
        guard isRecording else { return }

        // 프레임 간격 체크 (0.3초마다 캡처)
        if timestamp - lastFrameTime >= 0.3 {
            lastFrameTime = timestamp
            capturedFrames.append((timestamp: timestamp, image: image))
            print("📸 프레임 캡처: \(capturedFrames.count)번째 (t=\(String(format: "%.1f", timestamp))s)")

            // 디버그: 이미지 저장
            saveDebugImage(image, index: capturedFrames.count)
        }
    }

    private func saveDebugImage(_ image: UIImage, index: Int) {
        let documentsDirectory = FileManager.default.urls(
            for: .documentDirectory,
            in: .userDomainMask
        ).first!

        let fileName = "debug_frame_\(index).jpg"
        let fileURL = documentsDirectory.appendingPathComponent(fileName)

        if let data = image.jpegData(compressionQuality: 0.8) {
            try? data.write(to: fileURL)
            print("🖼️ 디버그 이미지 저장: \(fileURL.path)")
        }
    }

    /// 프레임 추가 (CVPixelBuffer에서 변환)
    func addFrame(_ pixelBuffer: CVPixelBuffer, timestamp: TimeInterval) {
        guard isRecording else { return }

        if timestamp - lastFrameTime >= 2.0 {
            lastFrameTime = timestamp

            if let image = imageFromPixelBuffer(pixelBuffer) {
                capturedFrames.append((timestamp: timestamp, image: image))
                print("📸 프레임 캡처: \(capturedFrames.count)번째 (t=\(String(format: "%.1f", timestamp))s)")
            }
        }
    }

    /// 녹화 중지 및 프레임 반환
    func stopRecording() -> [(timestamp: TimeInterval, image: UIImage)] {
        isRecording = false
        startTime = nil

        print("🎬 녹화 종료 - 총 \(capturedFrames.count)개 프레임 캡처됨")

        return capturedFrames
    }

    /// 캡처된 프레임 가져오기
    func getCapturedFrames() -> [(timestamp: TimeInterval, image: UIImage)] {
        return capturedFrames
    }

    /// CVPixelBuffer를 UIImage로 변환
    private func imageFromPixelBuffer(_ pixelBuffer: CVPixelBuffer) -> UIImage? {
        let ciImage = CIImage(cvPixelBuffer: pixelBuffer)
        let context = CIContext()

        guard let cgImage = context.createCGImage(ciImage, from: ciImage.extent) else {
            return nil
        }

        return UIImage(cgImage: cgImage)
    }

    // MARK: - 비디오 생성

    /// 캡처된 프레임들을 MP4 비디오로 변환
    func createVideoFromFrames() async -> URL? {
        guard !capturedFrames.isEmpty else {
            print("❌ 프레임이 없어 비디오 생성 불가")
            return nil
        }

        let documentsDirectory = FileManager.default.urls(
            for: .documentDirectory,
            in: .userDomainMask
        ).first!

        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        let timestamp = dateFormatter.string(from: Date())

        let outputURL = documentsDirectory.appendingPathComponent("scan_\(timestamp).mp4")

        // 기존 파일 삭제
        try? FileManager.default.removeItem(at: outputURL)

        // 첫 프레임에서 크기 가져오기
        guard let firstImage = capturedFrames.first?.image else { return nil }
        let videoSize = CGSize(
            width: floor(firstImage.size.width / 16) * 16,  // 16의 배수로 맞춤
            height: floor(firstImage.size.height / 16) * 16
        )

        print("🎬 비디오 생성 시작: \(capturedFrames.count)개 프레임, 크기: \(videoSize)")

        do {
            let writer = try AVAssetWriter(outputURL: outputURL, fileType: .mp4)

            let videoSettings: [String: Any] = [
                AVVideoCodecKey: AVVideoCodecType.h264,
                AVVideoWidthKey: videoSize.width,
                AVVideoHeightKey: videoSize.height
            ]

            let writerInput = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
            writerInput.expectsMediaDataInRealTime = false

            let sourcePixelBufferAttributes: [String: Any] = [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32ARGB,
                kCVPixelBufferWidthKey as String: videoSize.width,
                kCVPixelBufferHeightKey as String: videoSize.height
            ]

            let adaptor = AVAssetWriterInputPixelBufferAdaptor(
                assetWriterInput: writerInput,
                sourcePixelBufferAttributes: sourcePixelBufferAttributes
            )

            writer.add(writerInput)
            writer.startWriting()
            writer.startSession(atSourceTime: .zero)

            // 프레임 레이트: 2fps (각 프레임 0.5초)
            let frameDuration = CMTime(value: 1, timescale: 2)

            for (index, frame) in capturedFrames.enumerated() {
                while !writerInput.isReadyForMoreMediaData {
                    try await Task.sleep(nanoseconds: 10_000_000) // 10ms
                }

                let presentationTime = CMTime(value: CMTimeValue(index), timescale: 2)

                if let pixelBuffer = pixelBufferFromImage(frame.image, size: videoSize) {
                    adaptor.append(pixelBuffer, withPresentationTime: presentationTime)
                    print("🎞️ 프레임 \(index + 1)/\(capturedFrames.count) 추가됨")
                }
            }

            writerInput.markAsFinished()
            await writer.finishWriting()

            if writer.status == .completed {
                let fileSize = (try? FileManager.default.attributesOfItem(atPath: outputURL.path)[.size] as? Int) ?? 0
                print("✅ 비디오 생성 완료: \(outputURL.lastPathComponent) (\(fileSize / 1024)KB)")
                return outputURL
            } else {
                print("❌ 비디오 생성 실패: \(writer.error?.localizedDescription ?? "알 수 없는 에러")")
                return nil
            }
        } catch {
            print("❌ 비디오 생성 에러: \(error.localizedDescription)")
            return nil
        }
    }

    /// UIImage를 CVPixelBuffer로 변환
    private func pixelBufferFromImage(_ image: UIImage, size: CGSize) -> CVPixelBuffer? {
        let attrs: [String: Any] = [
            kCVPixelBufferCGImageCompatibilityKey as String: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey as String: true
        ]

        var pixelBuffer: CVPixelBuffer?
        let status = CVPixelBufferCreate(
            kCFAllocatorDefault,
            Int(size.width),
            Int(size.height),
            kCVPixelFormatType_32ARGB,
            attrs as CFDictionary,
            &pixelBuffer
        )

        guard status == kCVReturnSuccess, let buffer = pixelBuffer else {
            return nil
        }

        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }

        guard let context = CGContext(
            data: CVPixelBufferGetBaseAddress(buffer),
            width: Int(size.width),
            height: Int(size.height),
            bitsPerComponent: 8,
            bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue
        ) else {
            return nil
        }

        // 이미지를 컨텍스트에 그리기
        context.translateBy(x: 0, y: size.height)
        context.scaleBy(x: 1, y: -1)

        UIGraphicsPushContext(context)
        image.draw(in: CGRect(origin: .zero, size: size))
        UIGraphicsPopContext()

        return buffer
    }
}

// MARK: - 프레임 분석 결과
struct FrameAnalysisResult {
    let timestamp: TimeInterval
    let image: UIImage
    let analysisResult: DefectAnalysisResult?
    let error: Error?
}

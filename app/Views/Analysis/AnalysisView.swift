//
//  AnalysisView.swift
//  app
//
//  Created by 임지혁 on 12/17/25.
//

import SwiftUI

/// AI 분석 진행 및 결과 화면
struct AnalysisView: View {
    let frames: [(timestamp: TimeInterval, image: UIImage)]
    let trajectory: [CameraFrameMetadata]

    @State private var isAnalyzing = false
    @State private var analysisComplete = false
    @State private var statusMessage = "준비 중..."
    @State private var detectedDefects: [Defect] = []

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                if isAnalyzing {
                    analysisProgressView
                } else if analysisComplete {
                    analysisResultView
                } else {
                    analysisReadyView
                }
            }
            .padding()
            .navigationTitle("AI 분석")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("닫기") {
                        dismiss()
                    }
                    .disabled(isAnalyzing)
                }
            }
        }
    }

    // MARK: - 분석 준비 뷰
    private var analysisReadyView: some View {
        let framesToAnalyze = min(frames.count, 15)
        let estimatedMinutes = (framesToAnalyze * 13) / 60
        let estimatedSeconds = (framesToAnalyze * 13) % 60

        return VStack(spacing: 32) {
            Spacer()

            Image(systemName: "brain")
                .font(.system(size: 80))
                .foregroundStyle(.purple)

            VStack(spacing: 8) {
                Text("AI 결함 분석")
                    .font(.title)
                    .fontWeight(.bold)

                if frames.count > 15 {
                    Text("\(frames.count)개 중 \(framesToAnalyze)개 프레임 분석")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    Text("\(frames.count)개 프레임을 분석합니다")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Text("예상 시간: 약 \(estimatedMinutes)분 \(estimatedSeconds)초")
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .padding(.top, 4)
            }

            Spacer()

            Button {
                startAnalysis()
            } label: {
                Text("분석 시작")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(.purple)
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            }
        }
    }

    // MARK: - 분석 진행 뷰
    private var analysisProgressView: some View {
        let remainingFrames = max(0, totalFrames - currentFrame)
        let remainingSeconds = remainingFrames * 13
        let remainingMinutes = remainingSeconds / 60
        let remainingSec = remainingSeconds % 60

        return VStack(spacing: 32) {
            Spacer()

            ProgressView()
                .scaleEffect(2)
                .padding()

            VStack(spacing: 8) {
                Text("분석 중...")
                    .font(.title2)
                    .fontWeight(.semibold)

                Text("\(currentFrame) / \(totalFrames) 프레임")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                ProgressView(value: Double(currentFrame), total: Double(max(1, totalFrames)))
                    .padding(.horizontal, 40)

                if remainingFrames > 0 {
                    Text("남은 시간: 약 \(remainingMinutes)분 \(remainingSec)초")
                        .font(.caption)
                        .foregroundStyle(.orange)
                        .padding(.top, 8)
                }

                Text("API 레이트 리밋 방지를 위해\n프레임당 13초 대기합니다")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .multilineTextAlignment(.center)
                    .padding(.top, 4)
            }

            Spacer()
        }
    }

    // MARK: - 분석 결과 뷰
    private var analysisResultView: some View {
        VStack(spacing: 24) {
            Image(systemName: detectedDefects.isEmpty ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 60))
                .foregroundStyle(detectedDefects.isEmpty ? .green : .orange)

            VStack(spacing: 8) {
                Text(detectedDefects.isEmpty ? "결함 없음" : "\(detectedDefects.count)개 결함 발견")
                    .font(.title2)
                    .fontWeight(.bold)

                Text(detectedDefects.isEmpty
                     ? "깨끗한 상태입니다"
                     : "아래에서 상세 내용을 확인하세요")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            if !detectedDefects.isEmpty {
                List {
                    ForEach(detectedDefects) { defect in
                        DefectRowView(defect: defect)
                    }
                }
                .listStyle(.plain)
            }

            Spacer()

            Button {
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
        }
    }

    // MARK: - 분석 시작
    private func startAnalysis() {
        isAnalyzing = true
        totalFrames = frames.count

        Task {
            let defects = await DefectAnalyzer.shared.analyzeFrames(
                frames,
                trajectory: trajectory
            ) { current, total in
                DispatchQueue.main.async {
                    self.currentFrame = current
                    self.totalFrames = total
                }
            }

            // 결함 저장
            DefectAnalyzer.shared.saveDefects(defects)

            DispatchQueue.main.async {
                self.detectedDefects = defects
                self.isAnalyzing = false
                self.analysisComplete = true
            }
        }
    }
}

// MARK: - 결함 행 뷰
struct DefectRowView: View {
    let defect: Defect

    var body: some View {
        HStack(spacing: 12) {
            // 썸네일
            if let imageData = defect.imageData,
               let image = UIImage(data: imageData) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 60, height: 60)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            } else {
                RoundedRectangle(cornerRadius: 8)
                    .fill(.gray.opacity(0.2))
                    .frame(width: 60, height: 60)
                    .overlay {
                        Image(systemName: "photo")
                            .foregroundStyle(.gray)
                    }
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(defect.type.rawValue)
                        .font(.headline)

                    Spacer()

                    severityBadge
                }

                Text(defect.description)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)

                Text("신뢰도: \(Int(defect.confidence * 100))%")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.vertical, 4)
    }

    private var severityBadge: some View {
        Text(defect.severity.rawValue)
            .font(.caption)
            .fontWeight(.medium)
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background(severityColor.opacity(0.2))
            .foregroundStyle(severityColor)
            .clipShape(Capsule())
    }

    private var severityColor: Color {
        switch defect.severity {
        case .minor: return .green
        case .moderate: return .orange
        case .severe: return .red
        }
    }
}

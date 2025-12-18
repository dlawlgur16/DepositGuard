//
//  ARResultView.swift
//  app
//
//  Created by 임지혁 on 12/18/25.
//

import SwiftUI

#if !targetEnvironment(simulator)
import RealityKit
import ARKit
import simd

/// 3D AR 결과 뷰어 - 결함 위치를 3D 공간에 핀으로 표시
struct ARResultView: View {
    let defects: [Defect]
    let usdzURL: URL?

    @State private var selectedDefect: Defect?
    @State private var showDefectDetail = false

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            // AR 뷰
            ARViewContainer(
                defects: defects,
                usdzURL: usdzURL,
                onPinTapped: { defect in
                    selectedDefect = defect
                    showDefectDetail = true
                }
            )
            .ignoresSafeArea()

            // 상단 오버레이
            VStack {
                // 헤더
                HStack {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.title)
                            .foregroundStyle(.white)
                            .shadow(radius: 4)
                    }

                    Spacer()

                    // 결함 카운터
                    HStack(spacing: 8) {
                        Image(systemName: "mappin.circle.fill")
                            .foregroundStyle(.red)
                        Text("\(defects.count)개 결함")
                            .fontWeight(.semibold)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(.ultraThinMaterial)
                    .clipShape(Capsule())
                }
                .padding()
                .padding(.top, 40)

                Spacer()

                // 하단 결함 리스트 (가로 스크롤)
                if !defects.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(defects) { defect in
                                DefectCardView(defect: defect, isSelected: selectedDefect?.id == defect.id)
                                    .onTapGesture {
                                        selectedDefect = defect
                                        showDefectDetail = true
                                    }
                            }
                        }
                        .padding(.horizontal)
                    }
                    .padding(.bottom, 30)
                }
            }
        }
        .sheet(isPresented: $showDefectDetail) {
            if let defect = selectedDefect {
                DefectDetailSheet(defect: defect)
                    .presentationDetents([.medium])
            }
        }
    }
}

// MARK: - AR View Container
struct ARViewContainer: UIViewRepresentable {
    let defects: [Defect]
    let usdzURL: URL?
    var onPinTapped: ((Defect) -> Void)?

    func makeUIView(context: Context) -> ARView {
        let arView = ARView(frame: .zero)

        // AR 세션 설정 (비 AR 모드 - 3D 뷰어)
        let config = ARWorldTrackingConfiguration()
        config.planeDetection = []
        arView.session.run(config)

        // 배경색 설정
        arView.environment.background = .color(.darkGray)

        // 조명 추가
        arView.environment.lighting.intensityExponent = 1.0

        context.coordinator.arView = arView
        context.coordinator.defects = defects

        // USDZ 모델 로드
        if let url = usdzURL {
            context.coordinator.loadUSDZModel(from: url)
        }

        // 결함 핀 추가
        context.coordinator.addDefectPins()

        // 탭 제스처 추가
        let tapGesture = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap(_:)))
        arView.addGestureRecognizer(tapGesture)

        return arView
    }

    func updateUIView(_ uiView: ARView, context: Context) {
        // 업데이트 필요시
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(onPinTapped: onPinTapped)
    }

    class Coordinator: NSObject {
        var arView: ARView?
        var defects: [Defect] = []
        var pinEntities: [UUID: ModelEntity] = [:]
        var onPinTapped: ((Defect) -> Void)?

        init(onPinTapped: ((Defect) -> Void)?) {
            self.onPinTapped = onPinTapped
        }

        func loadUSDZModel(from url: URL) {
            guard let arView = arView else { return }

            do {
                let modelEntity = try ModelEntity.loadModel(contentsOf: url)

                // 모델 스케일 조정 (방 크기에 맞게)
                modelEntity.scale = SIMD3<Float>(repeating: 0.1)

                // 앵커 생성 및 추가
                let anchor = AnchorEntity(world: SIMD3<Float>(0, -1, -2))
                anchor.addChild(modelEntity)
                arView.scene.addAnchor(anchor)

                print("✅ USDZ 모델 로드 완료: \(url.lastPathComponent)")
            } catch {
                print("❌ USDZ 모델 로드 실패: \(error.localizedDescription)")
                // 모델 없이 핀만 표시
            }
        }

        func addDefectPins() {
            guard let arView = arView else { return }

            for defect in defects {
                // 핀 생성 (빨간 구체)
                let pinMesh = MeshResource.generateSphere(radius: 0.03)
                let pinMaterial = SimpleMaterial(color: severityColor(defect.severity), isMetallic: false)
                let pinEntity = ModelEntity(mesh: pinMesh, materials: [pinMaterial])

                // 결함 위치에 배치
                let position = defect.position
                pinEntity.position = position

                // 콜리전 추가 (탭 감지용)
                pinEntity.generateCollisionShapes(recursive: false)

                // 애니메이션 효과 (위아래 떠다니기)
                addFloatingAnimation(to: pinEntity)

                // 라벨 추가
                addLabel(to: pinEntity, text: defect.type.rawValue)

                // 앵커에 추가
                let anchor = AnchorEntity(world: position)
                anchor.addChild(pinEntity)
                arView.scene.addAnchor(anchor)

                // 매핑 저장
                pinEntities[defect.id] = pinEntity

                print("📍 핀 추가: \(defect.type.rawValue) at \(position)")
            }
        }

        private func severityColor(_ severity: DefectSeverity) -> UIColor {
            switch severity {
            case .minor: return .systemYellow
            case .moderate: return .systemOrange
            case .severe: return .systemRed
            }
        }

        private func addFloatingAnimation(to entity: ModelEntity) {
            // 간단한 떠다니는 효과
            let originalY = entity.position.y

            Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak entity] timer in
                guard let entity = entity else {
                    timer.invalidate()
                    return
                }
                let time = Date().timeIntervalSince1970
                entity.position.y = originalY + Float(sin(time * 2) * 0.01)
            }
        }

        private func addLabel(to entity: ModelEntity, text: String) {
            // 텍스트 라벨 (빌보드)
            let textMesh = MeshResource.generateText(
                text,
                extrusionDepth: 0.001,
                font: .systemFont(ofSize: 0.02),
                containerFrame: .zero,
                alignment: .center,
                lineBreakMode: .byTruncatingTail
            )
            let textMaterial = SimpleMaterial(color: .white, isMetallic: false)
            let textEntity = ModelEntity(mesh: textMesh, materials: [textMaterial])
            textEntity.position = SIMD3<Float>(0, 0.05, 0)
            entity.addChild(textEntity)
        }

        @objc func handleTap(_ gesture: UITapGestureRecognizer) {
            guard let arView = arView else { return }

            let location = gesture.location(in: arView)

            // 레이캐스트로 탭된 엔티티 찾기
            let results = arView.entities(at: location)

            for entity in results {
                if let modelEntity = entity as? ModelEntity {
                    // 탭된 핀의 결함 찾기
                    for (defectId, pinEntity) in pinEntities {
                        if pinEntity == modelEntity || pinEntity.children.contains(where: { $0 == entity }) {
                            if let defect = defects.first(where: { $0.id == defectId }) {
                                // 햅틱 피드백
                                let generator = UIImpactFeedbackGenerator(style: .medium)
                                generator.impactOccurred()

                                onPinTapped?(defect)
                                return
                            }
                        }
                    }
                }
            }
        }
    }
}

// MARK: - 결함 카드 뷰
struct DefectCardView: View {
    let defect: Defect
    let isSelected: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // 썸네일
            if let imageData = defect.imageData,
               let image = UIImage(data: imageData) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 120, height: 80)
                    .clipped()
            } else {
                Rectangle()
                    .fill(.gray.opacity(0.3))
                    .frame(width: 120, height: 80)
                    .overlay {
                        Image(systemName: "photo")
                            .foregroundStyle(.gray)
                    }
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(defect.type.rawValue)
                    .font(.caption)
                    .fontWeight(.semibold)

                Text(defect.severity.rawValue)
                    .font(.caption2)
                    .foregroundStyle(severityColor)
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 8)
        }
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay {
            if isSelected {
                RoundedRectangle(cornerRadius: 12)
                    .stroke(.blue, lineWidth: 2)
            }
        }
    }

    private var severityColor: Color {
        switch defect.severity {
        case .minor: return .green
        case .moderate: return .orange
        case .severe: return .red
        }
    }
}

// MARK: - 결함 상세 시트
struct DefectDetailSheet: View {
    let defect: Defect
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // 이미지
                    if let imageData = defect.imageData,
                       let image = UIImage(data: imageData) {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .frame(maxHeight: 250)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }

                    // 정보
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("유형")
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(defect.type.rawValue)
                                .fontWeight(.semibold)
                        }

                        Divider()

                        HStack {
                            Text("심각도")
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(defect.severity.rawValue)
                                .fontWeight(.semibold)
                                .foregroundStyle(severityColor)
                        }

                        Divider()

                        HStack {
                            Text("신뢰도")
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text("\(Int(defect.confidence * 100))%")
                                .fontWeight(.semibold)
                        }

                        Divider()

                        VStack(alignment: .leading, spacing: 4) {
                            Text("설명")
                                .foregroundStyle(.secondary)
                            Text(defect.description)
                        }

                        Divider()

                        VStack(alignment: .leading, spacing: 4) {
                            Text("3D 위치")
                                .foregroundStyle(.secondary)
                            Text("X: \(String(format: "%.2f", defect.position.x))m")
                            Text("Y: \(String(format: "%.2f", defect.position.y))m (높이)")
                            Text("Z: \(String(format: "%.2f", defect.position.z))m")
                        }
                        .font(.caption)
                    }
                    .padding()
                    .background(.gray.opacity(0.1))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                .padding()
            }
            .navigationTitle(defect.type.rawValue)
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

    private var severityColor: Color {
        switch defect.severity {
        case .minor: return .green
        case .moderate: return .orange
        case .severe: return .red
        }
    }
}

#else

// MARK: - 시뮬레이터용 Stub
struct ARResultView: View {
    let defects: [Defect]
    let usdzURL: URL?

    var body: some View {
        VStack {
            Text("시뮬레이터에서는 AR 뷰를 사용할 수 없습니다")
                .foregroundStyle(.secondary)

            if !defects.isEmpty {
                List(defects) { defect in
                    Text("\(defect.type.rawValue): \(defect.description)")
                }
            }
        }
    }
}

#endif

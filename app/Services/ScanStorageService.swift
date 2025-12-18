//
//  ScanStorageService.swift
//  app
//
//  Created by 임지혁 on 12/18/25.
//

import Foundation

/// 스캔 데이터 저장 및 관리 서비스
class ScanStorageService {
    static let shared = ScanStorageService()

    private let fileManager = FileManager.default
    private var documentsDirectory: URL {
        fileManager.urls(for: .documentDirectory, in: .userDomainMask).first!
    }

    private init() {}

    // MARK: - USDZ 파일 관리

    /// 가장 최근 USDZ 파일 가져오기
    func getLatestUSDZ() -> URL? {
        let usdzFiles = getAllUSDZFiles()
        return usdzFiles.first  // 날짜순 정렬되어 있으므로 첫 번째가 최신
    }

    /// 모든 USDZ 파일 목록 (최신순)
    func getAllUSDZFiles() -> [URL] {
        do {
            let files = try fileManager.contentsOfDirectory(at: documentsDirectory, includingPropertiesForKeys: [.creationDateKey])

            let usdzFiles = files.filter { $0.pathExtension == "usdz" }

            // 생성일 기준 내림차순 정렬
            let sorted = usdzFiles.sorted { url1, url2 in
                let date1 = (try? url1.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? Date.distantPast
                let date2 = (try? url2.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? Date.distantPast
                return date1 > date2
            }

            return sorted
        } catch {
            print("❌ USDZ 파일 목록 조회 실패: \(error.localizedDescription)")
            return []
        }
    }

    // MARK: - Defect 파일 관리

    /// 가장 최근 결함 데이터 가져오기
    func getLatestDefects() -> [Defect] {
        guard let url = getLatestDefectsFile() else { return [] }

        do {
            let data = try Data(contentsOf: url)
            let defects = try JSONDecoder().decode([Defect].self, from: data)
            print("✅ 결함 데이터 로드: \(defects.count)개")
            return defects
        } catch {
            print("❌ 결함 데이터 로드 실패: \(error.localizedDescription)")
            return []
        }
    }

    /// 가장 최근 결함 파일 URL
    func getLatestDefectsFile() -> URL? {
        let defectFiles = getAllDefectFiles()
        return defectFiles.first
    }

    /// 모든 결함 파일 목록 (최신순)
    func getAllDefectFiles() -> [URL] {
        do {
            let files = try fileManager.contentsOfDirectory(at: documentsDirectory, includingPropertiesForKeys: [.creationDateKey])

            let defectFiles = files.filter { $0.lastPathComponent.hasPrefix("defects_") && $0.pathExtension == "json" }

            let sorted = defectFiles.sorted { url1, url2 in
                let date1 = (try? url1.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? Date.distantPast
                let date2 = (try? url2.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? Date.distantPast
                return date1 > date2
            }

            return sorted
        } catch {
            print("❌ 결함 파일 목록 조회 실패: \(error.localizedDescription)")
            return []
        }
    }

    // MARK: - Trajectory 파일 관리

    /// 가장 최근 Trajectory 가져오기
    func getLatestTrajectory() -> [CameraFrameMetadata] {
        guard let url = getLatestTrajectoryFile() else { return [] }

        do {
            let data = try Data(contentsOf: url)
            let trajectory = try JSONDecoder().decode([CameraFrameMetadata].self, from: data)
            print("✅ Trajectory 로드: \(trajectory.count)개 프레임")
            return trajectory
        } catch {
            print("❌ Trajectory 로드 실패: \(error.localizedDescription)")
            return []
        }
    }

    /// 가장 최근 Trajectory 파일 URL
    func getLatestTrajectoryFile() -> URL? {
        do {
            let files = try fileManager.contentsOfDirectory(at: documentsDirectory, includingPropertiesForKeys: [.creationDateKey])

            let trajectoryFiles = files.filter { $0.lastPathComponent.hasPrefix("trajectory_") && $0.pathExtension == "json" }

            let sorted = trajectoryFiles.sorted { url1, url2 in
                let date1 = (try? url1.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? Date.distantPast
                let date2 = (try? url2.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? Date.distantPast
                return date1 > date2
            }

            return sorted.first
        } catch {
            print("❌ Trajectory 파일 목록 조회 실패: \(error.localizedDescription)")
            return nil
        }
    }

    // MARK: - 정리

    /// 오래된 파일 정리 (최근 N개만 유지)
    func cleanupOldFiles(keepCount: Int = 5) {
        cleanupFiles(prefix: "scan_", extension: "usdz", keepCount: keepCount)
        cleanupFiles(prefix: "defects_", extension: "json", keepCount: keepCount)
        cleanupFiles(prefix: "trajectory_", extension: "json", keepCount: keepCount)
        cleanupFiles(prefix: "debug_frame_", extension: "jpg", keepCount: 0)  // 디버그 이미지는 모두 삭제
    }

    private func cleanupFiles(prefix: String, extension ext: String, keepCount: Int) {
        do {
            let files = try fileManager.contentsOfDirectory(at: documentsDirectory, includingPropertiesForKeys: [.creationDateKey])

            let matchingFiles = files.filter {
                $0.lastPathComponent.hasPrefix(prefix) && $0.pathExtension == ext
            }

            let sorted = matchingFiles.sorted { url1, url2 in
                let date1 = (try? url1.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? Date.distantPast
                let date2 = (try? url2.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? Date.distantPast
                return date1 > date2
            }

            // keepCount 이후의 파일 삭제
            if sorted.count > keepCount {
                for file in sorted.dropFirst(keepCount) {
                    try fileManager.removeItem(at: file)
                    print("🗑️ 삭제됨: \(file.lastPathComponent)")
                }
            }
        } catch {
            print("❌ 파일 정리 실패: \(error.localizedDescription)")
        }
    }

    /// Documents 디렉토리 내 모든 파일 목록 (디버깅용)
    func listAllFiles() {
        do {
            let files = try fileManager.contentsOfDirectory(at: documentsDirectory, includingPropertiesForKeys: [.fileSizeKey])
            print("📁 Documents 디렉토리 파일 목록:")
            for file in files {
                let size = (try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                print("  - \(file.lastPathComponent) (\(size / 1024)KB)")
            }
        } catch {
            print("❌ 파일 목록 조회 실패: \(error.localizedDescription)")
        }
    }
}

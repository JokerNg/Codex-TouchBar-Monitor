import Foundation

enum AntigravityUsageError: LocalizedError {
    case cliNotFound
    case timedOut
    case executionFailed(String)
    case malformedResponse
    case cliStatusFailed(String)

    var errorDescription: String? {
        switch self {
        case .cliNotFound:
            return L10n.isEnglish
                ? "agy CLI not found in PATH or ~/.local/bin/agy."
                : "未在 PATH 或 ~/.local/bin/agy 找到 agy CLI。"
        case .timedOut:
            return L10n.isEnglish
                ? "agy usage timed out."
                : "agy usage 执行超时。"
        case .executionFailed(let message):
            return message
        case .malformedResponse:
            return L10n.isEnglish
                ? "agy usage returned an unexpected JSON response."
                : "agy usage 返回了无法解析的 JSON 数据。"
        case .cliStatusFailed(let status):
            return L10n.isEnglish
                ? "agy usage failed with status: \(status)."
                : "agy usage 返回失败状态：\(status)。"
        }
    }
}

final class AntigravityUsageClient {
    private let queue = DispatchQueue(label: "CodexTouchBarMonitor.AntigravityUsageClient")
    private let timeoutSeconds: TimeInterval = 25

    static var isAvailable: Bool {
        resolveExecutableURL() != nil
    }

    private static func resolveExecutableURL() -> URL? {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let pathCandidates = ProcessInfo.processInfo.environment["PATH"]?
            .split(separator: ":")
            .map { URL(fileURLWithPath: String($0)).appendingPathComponent("agy") } ?? []
        let fixedCandidates = [
            home.appendingPathComponent(".local/bin/agy"),
            URL(fileURLWithPath: "/opt/homebrew/bin/agy"),
            URL(fileURLWithPath: "/usr/local/bin/agy")
        ]
        return (pathCandidates + fixedCandidates).first {
            FileManager.default.isExecutableFile(atPath: $0.path)
        }
    }

    func fetchUsage(completion: @escaping (Result<AgyUsageCLIResponse, Error>) -> Void) {
        let queue = self.queue
        queue.async { [weak self] in
            guard let self else { return }
            guard let executableURL = Self.resolveExecutableURL() else {
                DispatchQueue.main.async {
                    completion(.failure(AntigravityUsageError.cliNotFound))
                }
                return
            }

            let process = Process()
            let outputPipe = Pipe()
            let errorPipe = Pipe()

            process.executableURL = executableURL
            process.arguments = ["usage", "--json"]
            process.environment = self.makeEnvironment()
            process.standardOutput = outputPipe
            process.standardError = errorPipe

            var stdoutData = Data()
            var stderrData = Data()
            var finished = false
            var timeoutItem: DispatchWorkItem?

            func finish(_ result: Result<AgyUsageCLIResponse, Error>) {
                guard !finished else { return }
                finished = true
                timeoutItem?.cancel()
                timeoutItem = nil
                outputPipe.fileHandleForReading.readabilityHandler = nil
                errorPipe.fileHandleForReading.readabilityHandler = nil
                DispatchQueue.main.async {
                    completion(result)
                }
            }

            outputPipe.fileHandleForReading.readabilityHandler = { handle in
                let chunk = handle.availableData
                guard !chunk.isEmpty else { return }
                queue.async {
                    stdoutData.append(chunk)
                }
            }

            errorPipe.fileHandleForReading.readabilityHandler = { handle in
                let chunk = handle.availableData
                guard !chunk.isEmpty else { return }
                queue.async {
                    stderrData.append(chunk)
                }
            }

            let timeout = DispatchWorkItem { [weak process] in
                guard !finished else { return }
                if process?.isRunning == true {
                    process?.terminate()
                }
                finish(.failure(AntigravityUsageError.timedOut))
            }
            timeoutItem = timeout

            process.terminationHandler = { proc in
                queue.async {
                    guard !finished else { return }
                    outputPipe.fileHandleForReading.readabilityHandler = nil
                    errorPipe.fileHandleForReading.readabilityHandler = nil

                    let remainingOut = outputPipe.fileHandleForReading.readDataToEndOfFile()
                    if !remainingOut.isEmpty { stdoutData.append(remainingOut) }
                    let remainingErr = errorPipe.fileHandleForReading.readDataToEndOfFile()
                    if !remainingErr.isEmpty { stderrData.append(remainingErr) }

                    guard proc.terminationStatus == 0 else {
                        let stderrText = String(data: stderrData, encoding: .utf8)?
                            .trimmingCharacters(in: .whitespacesAndNewlines)
                        let fallback = L10n.isEnglish
                            ? "agy usage exited with code \(proc.terminationStatus)."
                            : "agy usage 退出码异常（\(proc.terminationStatus)）。"
                        let message = (stderrText?.isEmpty == false ? stderrText! : fallback)
                            .split(whereSeparator: \.isNewline)
                            .last
                            .map(String.init) ?? fallback
                        finish(.failure(AntigravityUsageError.executionFailed(message)))
                        return
                    }

                    do {
                        let decoded = try Self.decodeResponse(from: stdoutData)
                        if let status = decoded.status, !status.isEmpty, status.uppercased() != "SUCCESS" {
                            finish(.failure(AntigravityUsageError.cliStatusFailed(status)))
                            return
                        }
                        finish(.success(decoded))
                    } catch {
                        finish(.failure(AntigravityUsageError.malformedResponse))
                    }
                }
            }

            do {
                try process.run()
                queue.asyncAfter(deadline: .now() + self.timeoutSeconds, execute: timeout)
            } catch {
                finish(.failure(error))
            }
        }
    }

    private func makeEnvironment() -> [String: String] {
        var env = ProcessInfo.processInfo.environment
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        env["HOME"] = env["HOME"] ?? home
        let requiredPaths = [
            "\(home)/.local/bin",
            "/opt/homebrew/bin",
            "/usr/local/bin",
            "/usr/bin",
            "/bin"
        ]
        let existing = env["PATH"]?.split(separator: ":").map(String.init) ?? []
        let merged = requiredPaths + existing.filter { !requiredPaths.contains($0) }
        env["PATH"] = merged.joined(separator: ":")
        return env
    }

    private static func decodeResponse(from data: Data) throws -> AgyUsageCLIResponse {
        let decoder = JSONDecoder()
        if let direct = try? decoder.decode(AgyUsageCLIResponse.self, from: data) {
            return direct
        }
        guard let text = String(data: data, encoding: .utf8) else {
            throw AntigravityUsageError.malformedResponse
        }
        for line in text.split(whereSeparator: \.isNewline).reversed() {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard trimmed.hasPrefix("{"), let lineData = trimmed.data(using: .utf8) else {
                continue
            }
            if let decoded = try? decoder.decode(AgyUsageCLIResponse.self, from: lineData) {
                return decoded
            }
        }
        throw AntigravityUsageError.malformedResponse
    }
}

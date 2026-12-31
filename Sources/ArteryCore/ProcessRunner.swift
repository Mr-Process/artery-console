// Copyright (c) 2026 NovaTerra Ventures LLC
// SPDX-License-Identifier: MIT

import Foundation

public struct ProcessResult: Sendable {
    public let exitCode: Int32
    public let stdout: String
    public let stderr: String
    public let duration: TimeInterval

    public var ok: Bool { exitCode == 0 }
}

public enum ProcessFailure: Error, LocalizedError {
    case launch(String, String)
    case missingBinary(String)

    public var errorDescription: String? {
        switch self {
        case .launch(let path, let reason): return "Could not start \(path): \(reason)"
        case .missingBinary(let name): return "\(name) was not found. Set its path in Settings."
        }
    }
}

/// A child process whose exit is delivered on a background queue. Used for
/// long-running trail / cascade runs the operator can stop.
public final class RunningTask: @unchecked Sendable {
    public let executable: String
    private let process = Process()
    private let outPipe = Pipe()
    private let errPipe = Pipe()
    private let startedAt = Date()

    public init(executable: String, arguments: [String], workingDirectory: URL? = nil,
                environment: [String: String] = [:]) {
        self.executable = executable
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.currentDirectoryURL = workingDirectory
        var env = ProcessInfo.processInfo.environment
        let binDir = URL(fileURLWithPath: executable).deletingLastPathComponent().path
        env["PATH"] = (env["PATH"] ?? "") + ":" + binDir
        for (k, v) in environment { env[k] = v }
        process.environment = env
        process.standardOutput = outPipe
        process.standardError = errPipe
    }

    public var isRunning: Bool { process.isRunning }

    public func start(onExit: @escaping @Sendable (ProcessResult) -> Void) throws {
        let p = process
        let out = outPipe
        let err = errPipe
        let started = startedAt
        p.terminationHandler = { proc in
            let o = out.fileHandleForReading.readDataToEndOfFile()
            let e = err.fileHandleForReading.readDataToEndOfFile()
            let res = ProcessResult(
                exitCode: proc.terminationStatus,
                stdout: String(decoding: o, as: UTF8.self),
                stderr: String(decoding: e, as: UTF8.self),
                duration: Date().timeIntervalSince(started)
            )
            onExit(res)
        }
        do { try p.run() } catch {
            throw ProcessFailure.launch(executable, error.localizedDescription)
        }
    }

    public func terminate() {
        if process.isRunning { process.terminate() }
    }
}

public enum ProcessRunner {
    /// Run to completion and collect stdout / stderr. Bounded by `timeout`.
    public static func run(executable: String, arguments: [String],
                           workingDirectory: URL? = nil,
                           environment: [String: String] = [:],
                           stdin: String? = nil,
                           timeout: TimeInterval = 120) async -> ProcessResult {
        guard FileManager.default.isExecutableFile(atPath: executable) else {
            return ProcessResult(exitCode: 127, stdout: "", stderr: "not executable: \(executable)", duration: 0)
        }
        return await withCheckedContinuation { cont in
            DispatchQueue.global(qos: .userInitiated).async {
                let started = Date()
                let p = Process()
                p.executableURL = URL(fileURLWithPath: executable)
                p.arguments = arguments
                p.currentDirectoryURL = workingDirectory
                var env = ProcessInfo.processInfo.environment
                let binDir = URL(fileURLWithPath: executable).deletingLastPathComponent().path
                env["PATH"] = (env["PATH"] ?? "") + ":" + binDir
                for (k, v) in environment { env[k] = v }
                p.environment = env
                let out = Pipe()
                let err = Pipe()
                p.standardOutput = out
                p.standardError = err
                var inputPipe: Pipe?
                if stdin != nil {
                    let pipe = Pipe()
                    p.standardInput = pipe
                    inputPipe = pipe
                }
                do {
                    try p.run()
                } catch {
                    cont.resume(returning: ProcessResult(exitCode: 126, stdout: "", stderr: error.localizedDescription, duration: 0))
                    return
                }
                if let inputPipe, let stdin {
                    inputPipe.fileHandleForWriting.write(Data(stdin.utf8))
                    try? inputPipe.fileHandleForWriting.close()
                }
                var outData = Data()
                var errData = Data()
                let group = DispatchGroup()
                group.enter()
                DispatchQueue.global().async {
                    outData = out.fileHandleForReading.readDataToEndOfFile()
                    group.leave()
                }
                group.enter()
                DispatchQueue.global().async {
                    errData = err.fileHandleForReading.readDataToEndOfFile()
                    group.leave()
                }
                let deadline = Date().addingTimeInterval(timeout)
                while p.isRunning && Date() < deadline {
                    usleep(20_000)
                }
                if p.isRunning {
                    p.terminate()
                    usleep(150_000)
                    if p.isRunning { kill(p.processIdentifier, SIGKILL) }
                }
                p.waitUntilExit()
                group.wait()
                let res = ProcessResult(
                    exitCode: p.terminationStatus,
                    stdout: String(decoding: outData, as: UTF8.self),
                    stderr: String(decoding: errData, as: UTF8.self),
                    duration: Date().timeIntervalSince(started)
                )
                cont.resume(returning: res)
            }
        }
    }
}

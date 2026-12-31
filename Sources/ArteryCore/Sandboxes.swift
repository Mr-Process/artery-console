// Copyright (c) 2026 NovaTerra Ventures LLC
// SPDX-License-Identifier: MIT

import Foundation

/// Container / terminal backends a step can run in. Each adapter builds the
/// exact local command or HTTP request it would use; the app runs it when the
/// CLI or credential is present.
public enum SandboxBackend: String, CaseIterable, Codable, Identifiable, Sendable {
    case docker, modal, daytona, vercel

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .docker: return "Docker"
        case .modal: return "Modal"
        case .daytona: return "Daytona"
        case .vercel: return "Vercel Sandbox"
        }
    }

    public var symbol: String {
        switch self {
        case .docker: return "shippingbox"
        case .modal: return "cloud"
        case .daytona: return "bolt.horizontal.cloud"
        case .vercel: return "triangle"
        }
    }

    /// CLI the adapter invokes, when it has one.
    public var cliName: String? {
        switch self {
        case .docker: return "docker"
        case .modal: return "modal"
        case .daytona: return nil
        case .vercel: return nil
        }
    }

    /// Environment variables the adapter reads. Empty means no credential.
    public var credentialEnv: [String] {
        switch self {
        case .docker: return []
        case .modal: return ["MODAL_TOKEN_ID", "MODAL_TOKEN_SECRET"]
        case .daytona: return ["DAYTONA_API_KEY", "DAYTONA_SANDBOX_ID"]
        case .vercel: return ["VERCEL_TOKEN", "VERCEL_SANDBOX_NAME"]
        }
    }

    public var setupNote: String {
        switch self {
        case .docker: return "Runs docker run --rm -i --network none <image> sh -lc <command>. Install Docker Desktop or colima for this Mac."
        case .modal: return "Runs modal run with a generated sandbox script. Needs the modal CLI and MODAL_TOKEN_ID / MODAL_TOKEN_SECRET."
        case .daytona: return "POSTs the command to a Daytona sandbox's toolbox. Needs DAYTONA_API_KEY and DAYTONA_SANDBOX_ID."
        case .vercel: return "POSTs the command to a Vercel Sandbox. Needs VERCEL_TOKEN and VERCEL_SANDBOX_NAME."
        }
    }
}

public struct SandboxPlan: Hashable, Sendable {
    public enum Transport: Hashable, Sendable {
        case cli(executable: String, arguments: [String], stdin: String?, files: [String: String])
        case http(method: String, url: String, headers: [String: String], body: String)
    }

    public let backend: SandboxBackend
    public let transport: Transport
    public let missing: [String]
    public let summary: String

    public var ready: Bool { missing.isEmpty }
}

/// Turns a backend + shell command into the concrete invocation. Pure: no
/// process is started and nothing is sent.
public enum SandboxPlanner {

    public static let dockerImage = "alpine:3.20"

    public static func findExecutable(_ name: String) -> String? {
        let envPath = ProcessInfo.processInfo.environment["PATH"] ?? "/usr/local/bin:/opt/homebrew/bin:/usr/bin:/bin"
        for dir in envPath.split(separator: ":") {
            let path = "\(dir)/\(name)"
            if FileManager.default.isExecutableFile(atPath: path) { return path }
        }
        for extra in ["/usr/local/bin", "/opt/homebrew/bin", "/usr/bin", "/bin"] {
            let path = "\(extra)/\(name)"
            if FileManager.default.isExecutableFile(atPath: path) { return path }
        }
        return nil
    }

    public static func plan(backend: SandboxBackend, command: String,
                            credentials: [String: String] = [:],
                            find: (String) -> String? = findExecutable) -> SandboxPlan {
        switch backend {
        case .docker:
            var missing: [String] = []
            let exe = find("docker") ?? "docker"
            if find("docker") == nil { missing.append("docker CLI") }
            let image = (credentials["ARTERY_SANDBOX_IMAGE"]?.isEmpty == false ? credentials["ARTERY_SANDBOX_IMAGE"]! : dockerImage)
            let args = ["run", "--rm", "-i", "--network", "none", image, "sh", "-lc", command]
            return SandboxPlan(backend: backend,
                               transport: .cli(executable: exe, arguments: args, stdin: nil, files: [:]),
                               missing: missing,
                               summary: "docker run --rm -i --network none \(image) sh -lc \(quoted(command))")

        case .modal:
            var missing: [String] = []
            let exe = find("modal") ?? "modal"
            if find("modal") == nil { missing.append("modal CLI") }
            for key in ["MODAL_TOKEN_ID", "MODAL_TOKEN_SECRET"] where (credentials[key] ?? "").isEmpty {
                missing.append(key)
            }
            let script = modalScript
            let args = ["run", "--quiet", "{{script}}", command]
            return SandboxPlan(backend: backend,
                               transport: .cli(executable: exe, arguments: args, stdin: nil,
                                               files: ["artery-modal-sandbox.py": script]),
                               missing: missing,
                               summary: "modal run artery-modal-sandbox.py \(quoted(command))")

        case .daytona:
            var missing: [String] = []
            let token = credentials["DAYTONA_API_KEY"] ?? ""
            let sandboxID = credentials["DAYTONA_SANDBOX_ID"] ?? ""
            if token.isEmpty { missing.append("DAYTONA_API_KEY") }
            if sandboxID.isEmpty { missing.append("DAYTONA_SANDBOX_ID") }
            let url = "https://proxy.app.daytona.io/toolbox/\(sandboxID)/process/execute"
            let body = json(["command": command])
            return SandboxPlan(backend: backend,
                               transport: .http(method: "POST", url: url,
                                                headers: ["Content-Type": "application/json",
                                                          "Authorization": "Bearer \(token)"],
                                                body: body),
                               missing: missing,
                               summary: "POST \(url)")

        case .vercel:
            var missing: [String] = []
            let token = credentials["VERCEL_TOKEN"] ?? ""
            let name = credentials["VERCEL_SANDBOX_NAME"] ?? ""
            if token.isEmpty { missing.append("VERCEL_TOKEN") }
            if name.isEmpty { missing.append("VERCEL_SANDBOX_NAME") }
            let url = "https://api.vercel.com/v3/sandboxes/\(name)/cmd"
            let body = json(["command": command, "wait": true])
            return SandboxPlan(backend: backend,
                               transport: .http(method: "POST", url: url,
                                                headers: ["Content-Type": "application/json",
                                                          "Authorization": "Bearer \(token)"],
                                                body: body),
                               missing: missing,
                               summary: "POST \(url)")
        }
    }

    /// Write any plan files to a temp directory and return the arguments with
    /// the `{{script}}` placeholder substituted.
    public static func materialize(_ plan: SandboxPlan) -> (executable: String, arguments: [String], stdin: String?, tempDir: String?) {
        switch plan.transport {
        case .http:
            return ("", [], nil, nil)
        case .cli(let executable, let arguments, let stdin, let files):
            guard !files.isEmpty else { return (executable, arguments, stdin, nil) }
            let dir = NSTemporaryDirectory() + "artery-sandbox-\(UUID().uuidString)"
            try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            var replacements: [String: String] = [:]
            for (name, content) in files {
                let path = dir + "/" + name
                try? content.write(toFile: path, atomically: true, encoding: .utf8)
                replacements["{{script}}"] = path
            }
            let args = arguments.map { arg in
                var out = arg
                for (key, value) in replacements { out = out.replacingOccurrences(of: key, with: value) }
                return out
            }
            return (executable, args, stdin, dir)
        }
    }

    /// Run a plan. Returns a short text receipt for the UI.
    public static func execute(_ plan: SandboxPlan, timeout: TimeInterval = 120) async -> String {
        guard plan.ready else {
            return "Not ready: missing \(plan.missing.joined(separator: ", "))."
        }
        switch plan.transport {
        case .http(let method, let url, let headers, let body):
            guard let target = URL(string: url) else { return "Bad URL." }
            var req = URLRequest(url: target)
            req.httpMethod = method
            req.timeoutInterval = timeout
            req.httpBody = Data(body.utf8)
            for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
            do {
                let (data, response) = try await URLSession.shared.data(for: req)
                let code = (response as? HTTPURLResponse)?.statusCode ?? 0
                let text = String(decoding: data, as: UTF8.self)
                return code >= 200 && code < 300 ? text : "HTTP \(code): \(text.prefix(300))"
            } catch {
                return "Request failed: \(error.localizedDescription)"
            }
        case .cli:
            let (exe, args, stdin, _) = materialize(plan)
            let result = await ProcessRunner.run(executable: exe, arguments: args, stdin: stdin, timeout: timeout)
            if result.exitCode == 0 { return result.stdout.trimmingCharacters(in: .whitespacesAndNewlines) }
            let err = result.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            return "exit \(result.exitCode): \(err.isEmpty ? result.stdout.prefix(300) : err.prefix(300))"
        }
    }

    /// The Modal app the `modal run` adapter passes its command to.
    public static let modalScript = """
    import modal, subprocess, sys

    app = modal.App("artery-sandbox")
    image = modal.Image.debian_slim()

    @app.function(image=image, timeout=600)
    def run(command: str):
        p = subprocess.run(command, shell=True, capture_output=True, text=True)
        print(p.stdout, end="")
        if p.stderr:
            print(p.stderr, end="", file=sys.stderr)
        sys.exit(p.returncode)

    @app.local_entrypoint()
    def main():
        run.remote(sys.argv[1])
    """

    private static func quoted(_ s: String) -> String {
        s.contains(" ") ? "\"\(s)\"" : s
    }

    private static func json(_ object: [String: Any]) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]) else { return "{}" }
        return String(decoding: data, as: UTF8.self)
    }
}

// Copyright (c) 2026 NovaTerra Ventures LLC
// SPDX-License-Identifier: MIT

import Foundation

/// One skill shipped as a directory with a `SKILL.md` file: YAML frontmatter
/// (`name`, `description`, optional `requires.bins`) plus a markdown body.
public struct Skill: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let description: String
    public let path: String
    public let body: String
    public let requiresBins: [String]

    public init(id: String, name: String, description: String, path: String,
                body: String, requiresBins: [String] = []) {
        self.id = id
        self.name = name
        self.description = description
        self.path = path
        self.body = body
        self.requiresBins = requiresBins
    }

    public var directory: String {
        URL(fileURLWithPath: path).deletingLastPathComponent().path
    }

    public var requiresLabel: String {
        requiresBins.isEmpty ? "No binaries required" : "Requires \(requiresBins.joined(separator: ", "))"
    }
}

/// Reads `SKILL.md` files from a skills root (one directory per skill) and
/// exposes them to the agent. Default root is `~/.os3/skills`.
public enum SkillLoader {

    public static func defaultDirectory() -> String {
        let env = ProcessInfo.processInfo.environment
        if let override = env["ARTERY_SKILLS_DIR"], !override.isEmpty { return override }
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return "\(home)/.os3/skills"
    }

    /// Load every `SKILL.md` under `directory`, sorted by name.
    public static func load(directory: String) -> [Skill] {
        let fm = FileManager.default
        guard let entries = try? fm.contentsOfDirectory(atPath: directory) else { return [] }
        var skills: [Skill] = []
        for entry in entries {
            let skillFile = directory + "/" + entry + "/SKILL.md"
            guard let text = try? String(contentsOfFile: skillFile, encoding: .utf8) else { continue }
            if let skill = parse(markdown: text, fallbackName: entry, path: skillFile) {
                skills.append(skill)
            }
        }
        return skills.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// Parse one `SKILL.md`: frontmatter fields and the markdown body.
    public static func parse(markdown: String, fallbackName: String, path: String) -> Skill? {
        let lines = markdown.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        var name = fallbackName
        var description = ""
        var requiresBins: [String] = []
        var bodyLines: [String] = []
        var i = 0

        if let first = lines.first, first.trimmingCharacters(in: .whitespaces) == "---" {
            i = 1
            var frontmatter: [String] = []
            while i < lines.count, lines[i].trimmingCharacters(in: .whitespaces) != "---" {
                frontmatter.append(lines[i])
                i += 1
            }
            i = min(i + 1, lines.count) // skip the closing fence
            var inRequires = false
            for raw in frontmatter {
                let line = raw
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if trimmed.isEmpty || trimmed.hasPrefix("#") { continue }
                if inRequires, let colon = trimmed.firstIndex(of: ":") {
                    let key = trimmed[..<colon].trimmingCharacters(in: .whitespaces)
                    if key == "bins" {
                        requiresBins = parseInlineList(String(trimmed[trimmed.index(after: colon)...]))
                        continue
                    }
                }
                if inRequires && !line.hasPrefix(" ") && !line.hasPrefix("\t") { inRequires = false }
                guard let colon = trimmed.firstIndex(of: ":") else { continue }
                let key = trimmed[..<colon].trimmingCharacters(in: .whitespaces)
                let value = unquote(String(trimmed[trimmed.index(after: colon)...]))
                switch key {
                case "name":
                    if !value.isEmpty { name = value }
                case "description":
                    description = value
                case "requires":
                    inRequires = true
                    // Single-line form: requires: {bins: [uv, pip]}
                    if let open = value.firstIndex(of: "["), let close = value.lastIndex(of: "]"), open < close {
                        requiresBins = parseInlineList(String(value[value.index(after: open)..<close]))
                    }
                default:
                    break
                }
            }
        }
        bodyLines = Array(lines[min(i, lines.count)...])
        var body = bodyLines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        if description.isEmpty {
            // First non-heading sentence as a fallback description.
            let candidate = bodyLines.first(where: {
                let t = $0.trimmingCharacters(in: .whitespaces)
                return !t.isEmpty && !t.hasPrefix("#")
            }) ?? ""
            description = String(candidate.trimmingCharacters(in: .whitespaces).prefix(160))
        }
        if body.isEmpty { body = description }
        return Skill(id: fallbackName, name: name, description: description,
                     path: path, body: body, requiresBins: requiresBins)
    }

    public static func search(_ skills: [Skill], query: String) -> [Skill] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if q.isEmpty { return skills }
        return skills.filter {
            $0.name.lowercased().contains(q)
                || $0.description.lowercased().contains(q)
                || $0.body.lowercased().contains(q)
        }
    }

    /// The block prepended to a chat prompt when a skill is selected.
    public static func prompt(for skill: Skill) -> String {
        "Follow the \(skill.name) skill.\n\n\(skill.body)"
    }

    private static func unquote(_ raw: String) -> String {
        var v = raw.trimmingCharacters(in: .whitespaces)
        if v.count >= 2, v.hasPrefix("\""), v.hasSuffix("\"") {
            v = String(v.dropFirst().dropLast()).replacingOccurrences(of: "\\\"", with: "\"")
        } else if v.count >= 2, v.hasPrefix("'"), v.hasSuffix("'") {
            v = String(v.dropFirst().dropLast())
        }
        return v
    }

    private static func parseInlineList(_ raw: String) -> [String] {
        var s = raw.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("[") { s.removeFirst() }
        if s.hasSuffix("]") { s.removeLast() }
        return s.split(separator: ",").map {
            unquote(String($0)).trimmingCharacters(in: .whitespaces)
        }.filter { !$0.isEmpty }
    }
}

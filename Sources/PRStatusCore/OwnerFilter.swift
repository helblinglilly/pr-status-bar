import Foundation

/// Which repo owners (orgs or users, the part before the `/` in `owner/repo`) to show PRs from.
public struct OwnerFilter: Codable, Sendable, Equatable {
    public enum Mode: String, Codable, Sendable, CaseIterable, Identifiable {
        /// Every PR, whatever the owner.
        case all = "Show all"
        /// Only PRs from the listed owners.
        case only = "Only these"
        /// Every PR except those from the listed owners.
        case hide = "Hide these"
        public var id: String { rawValue }
    }

    public var mode: Mode
    public var owners: [String]

    public init(mode: Mode = .all, owners: [String] = []) {
        self.mode = mode
        self.owners = owners
    }

    public static func owner(of repo: String) -> String {
        String(repo.split(separator: "/", maxSplits: 1).first ?? Substring(repo))
    }

    /// GitHub logins are case-insensitive.
    public func lists(_ owner: String) -> Bool {
        owners.contains { $0.caseInsensitiveCompare(owner) == .orderedSame }
    }

    public func includes(repo: String) -> Bool {
        switch mode {
        case .all: true
        case .only: lists(Self.owner(of: repo))
        case .hide: !lists(Self.owner(of: repo))
        }
    }

    /// Adds or removes `owner` from the list.
    public mutating func toggle(_ owner: String) {
        let owner = owner.trimmingCharacters(in: .whitespaces)
        guard !owner.isEmpty else { return }
        if lists(owner) {
            owners.removeAll { $0.caseInsensitiveCompare(owner) == .orderedSame }
        } else {
            owners.append(owner)
        }
    }
}

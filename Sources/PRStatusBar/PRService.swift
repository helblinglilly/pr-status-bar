import Foundation
import PRStatusCore

@MainActor
final class PRService: ObservableObject {
    enum State {
        case loading
        case loaded([PullRequest])
        case error(String)
    }

    enum Tab: String, CaseIterable, Identifiable {
        case open = "Open"
        case merged = "Merged"
        var id: String { rawValue }
    }

    @Published private(set) var state: State = .loading
    @Published private(set) var merged: [MergedPullRequest] = []
    @Published private(set) var mergedError: String?
    @Published var tab: Tab = .open
    @Published private(set) var lastUpdated: Date?
    /// Text typed into the options window's "add owner" field.
    @Published var ownerDraft = ""
    @Published var filter: OwnerFilter {
        didSet {
            guard filter != oldValue else { return }
            if let data = try? JSONEncoder().encode(filter) { UserDefaults.standard.set(data, forKey: Self.filterKey) }
            applyFilter()
        }
    }

    /// Off by default. While on, the dropdown shows only open PRs and merged ones aren't fetched.
    @Published var hideMerged = UserDefaults.standard.bool(forKey: PRService.hideMergedKey) {
        didSet {
            UserDefaults.standard.set(hideMerged, forKey: Self.hideMergedKey)
            if hideMerged {
                tab = .open
            } else {
                Task { await refreshMerged(); applyFilter() }
            }
        }
    }

    // Unfiltered results of the last fetch, so a filter change shows at once without refetching.
    private var allOpen: [PullRequest]?
    private var allMerged: [MergedPullRequest] = []
    private var loop: Task<Void, Never>?

    private static let filterKey = "ownerFilter"
    private static let hideMergedKey = "hideMergedTab"

    init() {
        filter = UserDefaults.standard.data(forKey: Self.filterKey)
            .flatMap { try? JSONDecoder().decode(OwnerFilter.self, from: $0) } ?? OwnerFilter()
    }

    /// Owners seen in the last fetch plus any already listed, for the options window.
    var knownOwners: [String] {
        let seen = ((allOpen ?? []).map(\.repo) + allMerged.map(\.repo)).map(OwnerFilter.owner(of:))
        var result: [String] = []
        for owner in seen + filter.owners where !result.contains(where: { $0.caseInsensitiveCompare(owner) == .orderedSame }) {
            result.append(owner)
        }
        return result.sorted { $0.lowercased() < $1.lowercased() }
    }

    func addDraftOwner() {
        let owner = ownerDraft.trimmingCharacters(in: .whitespaces)
        if !owner.isEmpty && !filter.lists(owner) { filter.toggle(owner) }
        ownerDraft = ""
    }

    private func applyFilter() {
        if let allOpen {
            state = .loaded(allOpen.filter { filter.includes(repo: $0.repo) })
        }
        merged = Array(allMerged.filter { filter.includes(repo: $0.repo) }.prefix(Config.mergedLimit))
    }

    private static let interval: Duration = .seconds(120)

    func start() {
        guard loop == nil else { return }
        loop = Task {
            while !Task.isCancelled {
                await refresh()
                try? await Task.sleep(for: Self.interval)
            }
        }
    }

    func refresh() async {
        do {
            let data = try await GH.run(["api", "graphql", "-f", "query=\(Config.graphQL)"])
            let prs = try GitHubResponse.parse(data)
            allOpen = prs.sorted { ($0.isReady ? 0 : 1, $0.number) < ($1.isReady ? 0 : 1, $1.number) }
            lastUpdated = Date()
        } catch {
            allOpen = nil
            state = .error(String(describing: error))
        }
        if !hideMerged { await refreshMerged() }
        applyFilter()
    }

    private func refreshMerged() async {
        do {
            let data = try await GH.run(["api", "graphql", "-f", "query=\(Config.mergedGraphQL)"])
            allMerged = try GitHubResponse.parseMerged(data, limit: .max)
            mergedError = nil
        } catch {
            mergedError = String(describing: error)
        }
    }
}

/// Shells out to the `gh` CLI so the app reuses the existing login and never stores a token.
enum GH {
    struct Failure: Error, CustomStringConvertible {
        let description: String
    }

    // GUI apps don't inherit the shell PATH.
    private static let candidates = ["/opt/homebrew/bin/gh", "/usr/local/bin/gh", "/usr/bin/gh"]

    static func run(_ args: [String]) async throws -> Data {
        guard let gh = candidates.first(where: FileManager.default.isExecutableFile) else {
            throw Failure(description: "gh CLI not found. brew install gh && gh auth login")
        }
        return try await withCheckedThrowingContinuation { continuation in
            let process = Process()
            let out = Pipe(), err = Pipe()
            process.executableURL = URL(fileURLWithPath: gh)
            process.arguments = args
            process.standardOutput = out
            process.standardError = err
            process.terminationHandler = { p in
                let data = out.fileHandleForReading.readDataToEndOfFile()
                if p.terminationStatus == 0 {
                    continuation.resume(returning: data)
                } else {
                    let message = String(decoding: err.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                    continuation.resume(throwing: Failure(description: message.trimmingCharacters(in: .whitespacesAndNewlines)))
                }
            }
            do { try process.run() } catch { continuation.resume(throwing: error) }
        }
    }
}

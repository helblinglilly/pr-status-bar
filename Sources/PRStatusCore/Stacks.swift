import Foundation

/// One PR inside a stack. `depth` is 0 for the bottom PR, 1 for the PRs on top of it, and so on.
public struct StackEntry: Identifiable, Sendable, Equatable {
    public let pr: PullRequest
    public let depth: Int
    public var id: String { pr.id }
}

public enum ListItem: Identifiable, Sendable, Equatable {
    case single(PullRequest)
    case stack([StackEntry])

    public var id: String {
        switch self {
        case .single(let pr): pr.id
        case .stack(let entries): "stack:" + entries[0].id
        }
    }
}

public enum Stacks {
    /// GitHub's page for the stack, when its PRs were made with GitHub stacked PRs
    /// (github.com/<repo>/stack/<number>). Stacks found only by branch names have none.
    public static func url(_ entries: [StackEntry]) -> URL? {
        guard let pr = entries.first(where: { $0.pr.stackNumber != nil }), let number = pr.pr.stackNumber else { return nil }
        return URL(string: "https://github.com/\(pr.pr.repo)/stack/\(number)")
    }

    /// Groups PRs into stacks: a PR whose base branch is another PR's head branch
    /// (same repo) sits on top of that PR. Lone PRs stay single and
    /// come first, so none of them can read as part of the stack below. Within each
    /// kind, items keep the order of `prs` by their bottom PR; inside a stack the
    /// bottom comes first.
    public static func group(_ prs: [PullRequest]) -> [ListItem] {
        func parent(of pr: PullRequest) -> PullRequest? {
            prs.first { $0.repo == pr.repo && $0.headRef == pr.baseRef && $0.id != pr.id }
        }
        let children = Dictionary(grouping: prs.filter { parent(of: $0) != nil }) { parent(of: $0)!.id }

        var seen = Set<String>()
        func walk(_ pr: PullRequest, depth: Int) -> [StackEntry] {
            guard seen.insert(pr.id).inserted else { return [] }
            let kids = (children[pr.id] ?? []).sorted { $0.number < $1.number }
            return [StackEntry(pr: pr, depth: depth)] + kids.flatMap { walk($0, depth: depth + 1) }
        }

        var items: [ListItem] = []
        // Roots first; anything left over is part of a branch-name cycle, so show it as-is.
        for pr in prs.filter({ parent(of: $0) == nil }) + prs {
            let entries = walk(pr, depth: 0)
            if entries.count > 1 { items.append(.stack(entries)) }
            else if let only = entries.first { items.append(.single(only.pr)) }
        }
        return items.filter { if case .single = $0 { true } else { false } }
            + items.filter { if case .stack = $0 { true } else { false } }
    }
}

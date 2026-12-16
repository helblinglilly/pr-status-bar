// Plain-executable tests: SwiftPM and swift-testing don't work with the macOS 27 CLT.
import Foundation
import PRStatusCore

private var failures = 0

private func check(_ condition: Bool, _ message: String, line: Int = #line) {
    if !condition {
        failures += 1
        print("✗ line \(line): \(message)")
    }
}

private func node(number: Int, base: String = "main", head: String? = nil, repo: String = "o/r", stack: Int? = nil) -> String {
    """
    {"number":\(number),"title":"t","url":"https://github.com/o/r/pull/\(number)","isDraft":false,
     "reviewDecision":null,"mergeable":"MERGEABLE","baseRefName":"\(base)","headRefName":"\(head ?? "b\(number)")","stack":\(stack.map { #"{"number":\#($0)}"# } ?? "null"),
     "repository":{"nameWithOwner":"\(repo)"},
     "latestOpinionatedReviews":{"nodes":[]},"reviewThreads":{"nodes":[]},"commits":{"nodes":[]}}
    """
}

private func parseNodes(_ nodes: [String]) -> [PullRequest] {
    let json = #"{"data":{"organization":null,"search":{"nodes":[\#(nodes.joined(separator: ","))]}}}"#
    return try! GitHubResponse.parse(Data(json.utf8))
}

private func parse(reviews: String, threads: String = "[]", decision: String = "\"APPROVED\"", mergeable: String = "MERGEABLE") -> PullRequest {
    let json = """
    {"data":{
      "organization":{"team":{"members":{"nodes":[{"login":"senior"}]}}},
      "search":{"nodes":[{
        "number":1,"title":"t","url":"https://github.com/o/r/pull/1","isDraft":false,
        "reviewDecision":\(decision),"mergeable":"\(mergeable)","baseRefName":"main","headRefName":"b1","stack":null,
        "repository":{"nameWithOwner":"o/r"},
        "latestOpinionatedReviews":{"nodes":\(reviews)},
        "reviewThreads":{"nodes":\(threads)},
        "commits":{"nodes":[{"commit":{"statusCheckRollup":{"state":"SUCCESS"}}}]}
      }]}
    }}
    """
    return try! GitHubResponse.parse(Data(json.utf8))[0]
}

let senior = #"[{"state":"APPROVED","author":{"login":"senior"}}]"#

do {
    let pr = parse(reviews: senior)
    check(pr.seniorApprovers == ["senior"], "senior approver detected")
    check(pr.isReady, "senior-approved green PR is ready")
    check(!pr.needsAuthor, "ready PR doesn't need the author")
}

do {
    let pr = parse(reviews: #"[{"state":"APPROVED","author":{"login":"peer"}}]"#)
    check(pr.approvers == ["peer"], "peer approver listed")
    check(!pr.seniorApproved, "peer is not a senior")
    check(!pr.isReady, "peer-only approval is not ready")
}

do {
    let pr = parse(reviews: senior, threads: #"[{"isResolved":false},{"isResolved":true}]"#)
    check(pr.openThreads == 1, "only unresolved threads count")
    check(!pr.isReady && pr.needsAuthor, "open thread blocks and needs the author")
}

do {
    let pr = parse(reviews: "[]", decision: "null", mergeable: "CONFLICTING")
    check(pr.reviewDecision == nil, "null review decision parses")
    check(pr.hasConflicts && pr.needsAuthor, "conflicts need the author")
}

do {
    func merged(_ number: Int, _ at: String) -> String {
        #"{"number":\#(number),"title":"t\#(number)","url":"https://github.com/o/r/pull/\#(number)","mergedAt":"\#(at)","repository":{"nameWithOwner":"o/r"}}"#
    }
    let nodes = [
        merged(1, "2026-11-01T10:00:00Z"), merged(2, "2026-11-05T10:00:00Z"), merged(3, "2026-11-03T10:00:00Z"),
        merged(4, "2026-11-07T10:00:00Z"), merged(5, "2026-11-02T10:00:00Z"), merged(6, "2026-11-06T10:00:00Z"),
    ].joined(separator: ",")
    let json = #"{"data":{"search":{"nodes":[\#(nodes)]}}}"#
    let prs = try! GitHubResponse.parseMerged(Data(json.utf8))
    check(prs.map(\.number) == [4, 6, 2, 3, 5], "five most recently merged, newest first")
}

do {
    let prs = parseNodes([node(number: 1), node(number: 2, base: "b1"), node(number: 3, base: "b2"), node(number: 9)])
    let items = Stacks.group(prs)
    check(items.count == 2, "chain plus a lone PR make two items")
    check(items[0] == .single(prs[3]), "lone PRs come before stacks")
    if case .stack(let entries) = items[1] {
        check(entries.map(\.pr.number) == [1, 2, 3] && entries.map(\.depth) == [0, 1, 2], "chain is ordered bottom first")
    } else { check(false, "first item is a stack") }
}

do {
    let prs = parseNodes([node(number: 1), node(number: 2, base: "b1", stack: 7)])
    guard case .stack(let entries) = Stacks.group(prs)[0] else { fatalError("expected a stack") }
    check(Stacks.url(entries)?.absoluteString == "https://github.com/o/r/stack/7", "stack URL comes from the GitHub stack number")
    let plain = parseNodes([node(number: 1), node(number: 2, base: "b1")])
    guard case .stack(let plainEntries) = Stacks.group(plain)[0] else { fatalError("expected a stack") }
    check(Stacks.url(plainEntries) == nil, "branch-only stack has no GitHub URL")
}

do {
    let prs = parseNodes([node(number: 1), node(number: 2, base: "b1", repo: "o/other")])
    check(Stacks.group(prs).count == 2, "same branch name in another repo is not a stack")
}

do {
    let prs = parseNodes([node(number: 1, base: "b2"), node(number: 2, base: "b1")])
    let shown = Stacks.group(prs).reduce(0) { n, item in if case .stack(let e) = item { n + e.count } else { n + 1 } }
    check(shown == 2, "a branch cycle neither hangs nor drops PRs")
}

do {
    var filter = OwnerFilter()
    check(filter.includes(repo: "akeneo/x") && filter.includes(repo: "me/y"), "show all includes everything")
    filter.toggle("Akeneo")
    filter.mode = .only
    check(filter.includes(repo: "akeneo/x") && !filter.includes(repo: "me/y"), "only keeps listed owners, ignoring case")
    filter.mode = .hide
    check(!filter.includes(repo: "akeneo/x") && filter.includes(repo: "me/y"), "hide drops listed owners")
    filter.toggle("akeneo")
    check(filter.owners.isEmpty, "toggling a listed owner again removes it")
    check(OwnerFilter.owner(of: "helblinglilly/pr-status-bar") == "helblinglilly", "owner is the part before the slash")
}

if failures > 0 {
    print("\(failures) check(s) failed")
    exit(1)
}
print("✓ all checks passed")

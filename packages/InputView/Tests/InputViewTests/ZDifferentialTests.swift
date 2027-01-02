import Foundation
import XCTest
@testable import ChatInputText

extension Updated_ChatTextInputState {
    func oldReplacing(_ range: Range<Int>, with fragment: Updated_ChatTextInputState) -> Updated_ChatTextInputState {
        oldReplace(range, with: fragment, inheritingAt: nil, where: { _ in false })
    }

    func oldReplacingCharacters(in range: Range<Int>, with text: String) -> Updated_ChatTextInputState {
        let range = range.clamped(to: 0 ..< length)
        guard !text.isEmpty else { return oldReplacing(range, with: Updated_ChatTextInputState()) }
        let source = !range.isEmpty || range.lowerBound == 0 ? range.lowerBound : range.lowerBound - 1
        return oldReplacing(range, with: Updated_ChatTextInputState(string: text), inheritingAt: source) { _ in true }
    }

    func oldReplacing(_ range: Range<Int>, with fragment: Updated_ChatTextInputState, inheritingAt source: Int, where inherits: (ChatTextInputAttribute) -> Bool) -> Updated_ChatTextInputState {
        oldReplace(range, with: fragment, inheritingAt: fragment.length > 0 ? source : nil, where: inherits)
    }

    private func oldReplace(_ range: Range<Int>, with fragment: Updated_ChatTextInputState, inheritingAt source: Int?, where inherits: (ChatTextInputAttribute) -> Bool) -> Updated_ChatTextInputState {
        let range = range.clamped(to: 0 ..< length)
        let inserted = fragment.length
        let delta = inserted - range.count
        var result: [ChatTextInputAttribute] = []
        result.reserveCapacity(attributes.count + fragment.attributes.count)
        for attribute in attributes {
            let bounds = attribute.range
            if let source, bounds.contains(source), inherits(attribute) {
                let upper = bounds.upperBound > range.upperBound ? bounds.upperBound + delta : range.lowerBound + inserted
                result.append(attribute.updateRange(min(bounds.lowerBound, range.lowerBound) ..< upper))
            } else if bounds.upperBound <= range.lowerBound {
                result.append(attribute)
            } else if bounds.lowerBound >= range.upperBound {
                result.append(attribute.updateRange(bounds.lowerBound + delta ..< bounds.upperBound + delta))
            } else if inserted == 0, bounds.lowerBound < range.lowerBound, bounds.upperBound > range.upperBound {
                result.append(attribute.updateRange(bounds.lowerBound ..< bounds.upperBound + delta))
            } else {
                attribute.oldAppendParts(outside: range, shift: delta, to: &result)
            }
        }
        for attribute in fragment.attributes {
            result.append(attribute.updateRange(attribute.range.lowerBound + range.lowerBound ..< attribute.range.upperBound + range.lowerBound))
        }
        let updated = string.replacingUnits(in: range, with: fragment.string)
        let end = range.lowerBound + inserted
        return Updated_ChatTextInputState(string: updated, attributes: result, selectionRange: end ..< end)
    }

    func oldInserting(_ text: Updated_ChatTextInputState, replacing range: Range<Int>) -> Updated_ChatTextInputState {
        let inherits = range.lowerBound - 1 >= 0 && text.attributes.allSatisfy { attribute in
            switch attribute {
            case .animated, .uid, .url, .date: return true
            default: return false
            }
        }
        guard inherits else { return oldReplacing(range, with: text) }
        return oldReplacing(range, with: text, inheritingAt: range.lowerBound - 1) { attribute in
            switch attribute {
            case .animated:
                return false
            case .uid, .url, .date:
                let insertedHasKind = text.attributes.contains { $0.weight == attribute.weight && $0.range.contains(0) }
                return range.lowerBound > attribute.range.lowerBound && range.lowerBound < attribute.range.upperBound && range.upperBound <= attribute.range.upperBound && !insertedHasKind
            default:
                return true
            }
        }
    }

}

private extension ChatTextInputAttribute {
    func oldAppendParts(outside cut: Range<Int>, shift: Int, to result: inout [Self]) {
        if range.lowerBound < cut.lowerBound { result.append(updateRange(range.lowerBound ..< cut.lowerBound)) }
        if range.upperBound > cut.upperBound { result.append(updateRange(cut.upperBound + shift ..< range.upperBound + shift)) }
    }
}

private var seed: UInt64 = 0x9e3779b97f4a7c15
private func random(_ n: Int) -> Int { seed ^= seed << 13; seed ^= seed >> 7; seed ^= seed << 17; return Int(seed % UInt64(n)) }
private func pick<T>(_ a: [T]) -> T { a[random(a.count)] }
private let atoms = ["a", "b", "word", " ", "\n", "\r\n", "😀", "👨\u{200d}👩‍👧", "🇵🇱", "é", "e\u{301}", "\u{301}", "中", "\u{fffc}", "\u{0}", "\u{2028}", "`", "```", "• "]
private func randomRange(_ length: Int) -> Range<Int> {
    var lower = random(length + 1), upper = lower + random(max(1, length - lower + 1))
    switch random(16) {
    case 0: lower = -1 - random(4)
    case 1: upper = length + 1 + random(6)
    case 2: lower = length + random(4); upper = lower + random(4)
    case 3: lower = 0; upper = length
    case 4, 5, 6: upper = lower
    default: break
    }
    return lower ..< max(lower, upper)
}
private let strings = ["", "swift", "c", "a\"b", "é", "e\u{301}"]
private func randomAttribute(_ range: Range<Int>) -> ChatTextInputAttribute {
    switch random(13) {
    case 0: return .bold(range)
    case 1: return .italic(range)
    case 2: return .pre(range, pick(strings))
    case 3: return .code(range)
    case 4: return .strikethrough(range)
    case 5: return .uid(range, Int64(random(3)))
    case 6: return .url(range, pick(strings))
    case 7: return .spoiler(range)
    case 8: return .underline(range)
    case 9: return .animated(range, pick(strings), Int64(random(3)), nil, nil)
    case 10: return .date(range, Int32(random(3)))
    case 11: return .quote(range, random(2) == 0)
    default: return .analyticsExcluded(range)
    }
}
private func randomState(_ size: Int) -> Updated_ChatTextInputState {
    var text = ""
    for _ in 0 ..< random(size) { text += pick(atoms) }
    let length = text.utf16.count
    let count = length == 0 ? 0 : random(random(20) == 0 ? 30 : 6)
    let attributes = (0 ..< count).map { _ -> ChatTextInputAttribute in
        let lower = random(length)
        return randomAttribute(lower ..< lower + 1 + random(length - lower))
    }
    return Updated_ChatTextInputState(string: text, attributes: attributes, selectionRange: 0 ..< 0)
}

final class ZDifferentialTests: XCTestCase {
    func testOldAndNewEditsMatch() {
        var differ = 0
        var units = 0, marks = 0
        for round in 0 ..< 100_000 {
            let state = randomState(24), fragment = randomState(8)
            let range = randomRange(state.length)
            let source = range.lowerBound + random(3) - 1
            let bits = random(1 << 13)
            let inherits = { (attribute: ChatTextInputAttribute) in bits & (1 << attribute.weight) != 0 }
            units += state.length; marks += state.attributes.count + fragment.attributes.count
            let pairs: [(String, Updated_ChatTextInputState, Updated_ChatTextInputState)] = [
                ("selection", state.oldReplacing(range, with: fragment), state.replacing(range, with: fragment)),
                ("characters", state.oldReplacingCharacters(in: range, with: fragment.string), state.replacingCharacters(in: range, with: fragment.string)),
                ("insertion", state.oldInserting(fragment, replacing: range), state.inserting(fragment, replacing: range)),
                ("closure", state.oldReplacing(range, with: fragment, inheritingAt: source, where: inherits), state.replacing(range, with: fragment, inheritingAt: source, where: inherits)),
            ]
            for (name, old, new) in pairs where !(old.string.utf16.elementsEqual(new.string.utf16) && old.attributes == new.attributes && old.selectionRange == new.selectionRange) {
                differ += 1
                if differ <= 8 {
                    print("DIFF", round, name, range, source, bits, state.string.unicodeScalars.map { $0.escaped(asASCII: true) }.joined(), state.attributes, "+", fragment.string.unicodeScalars.map { $0.escaped(asASCII: true) }.joined(), fragment.attributes)
                    print("DIFF old", Array(old.string.utf16), old.attributes, old.selectionRange)
                    print("DIFF new", Array(new.string.utf16), new.attributes, new.selectionRange)
                }
            }
        }
        print("DIFFERENTIAL states 100000 operations 400000 units \(units) marks \(marks) different \(differ)")
        XCTAssertEqual(differ, 0)
        for (name, repeats, every, rounds) in [("empty", 0, 0, 2000), ("4KB-plain", 53, 0, 2000), ("4KB-100-marks", 53, 40, 500), ("64KB-200-marks", 840, 320, 100)] {
            let text = String(repeating: "A long line of typed words with a link and bold text in it, then more words.\n", count: repeats)
            let length = text.utf16.count
            let attributes: [ChatTextInputAttribute] = every == 0 ? [] : stride(from: 0, to: length - 20, by: every).enumerated().map { $0.offset % 2 == 0 ? .bold($0.element ..< $0.element + 10) : .url($0.element ..< $0.element + 10, "https://a.example") }
            let state = Updated_ChatTextInputState(string: text, attributes: attributes, selectionRange: 0 ..< 0)
            let at = length / 2 ..< length / 2
            let typed = Updated_ChatTextInputState(string: "x")
            let runs: [(String, () -> Int)] = [("old", { state.oldInserting(typed, replacing: at).attributes.count }), ("new", { state.inserting(typed, replacing: at).attributes.count })]
            for (label, edit) in runs + runs {
                let start = Date()
                var n = 0
                for _ in 0 ..< rounds { n += edit() }
                print("SPEED", name, label, Int(Date().timeIntervalSince(start) * 1_000_000) / rounds, "us", n / rounds, "marks")
            }
        }
    }
}

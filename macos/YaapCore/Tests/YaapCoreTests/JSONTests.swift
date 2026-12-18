import Foundation
import Testing
import YaapCore

extension JSON: CustomTestStringConvertible {
    /// Vector cases show their name in test results.
    public var testDescription: String { self["name"].string ?? serialized() }
}

@Suite("JSON")
struct JSONTests {
    @Test func parsesEveryKindOfValue() throws {
        let value = try JSON.parse(#" {"a": [1, -2, 3.5, true, false, null, "x"], "b": {}, "c": []} "#)
        #expect(value["a"][0] == 1)
        #expect(value["a"][1] == .number(.int(-2)))
        #expect(value["a"][2] == 3.5)
        #expect(value["a"][3] == true)
        #expect(value["a"][5] == .null)
        #expect(value["a"][6] == "x")
        #expect(value["b"] == [:])
        #expect(value["c"] == [])
        #expect(value["missing"] == .null)
        #expect(value["a"][99] == .null)
        #expect(value["a"]["not an object"] == .null)
    }

    @Test("integers and floats differ, as in serde_json")
    func numbers() throws {
        #expect(try JSON.parse("1") != JSON.parse("1.0"))
        #expect(try JSON.parse("1") == JSON.number(.int(1)))
        #expect(try JSON.parse("1e2") == 100.0)
        #expect(try JSON.parse("18446744073709551615").uint64 == UInt64.max)
        #expect(try JSON.parse("-9223372036854775808") == .number(.int(Int64.min)))
        // Too big for 64 bits: a float, like serde_json.
        #expect(try JSON.parse("18446744073709551616") == .number(.double(18446744073709551616)))
        #expect(try JSON.parse("1764345600123").uint64 == 1_764_345_600_123)
        #expect(try JSON.parse("-1").uint64 == nil)
        #expect(try JSON.parse("1.5").uint64 == nil)
        // Floats keep a decimal point when written, so they read back as floats.
        #expect(try JSON.parse(JSON.parse("2.0").serialized()) == 2.0)
    }

    @Test func objectsKeepKeyOrderButCompareWithoutIt() throws {
        let a = try JSON.parse(#"{"z": 1, "a": 2, "m": 3}"#)
        let b = try JSON.parse(#"{"a": 2, "m": 3, "z": 1}"#)
        #expect(a == b)
        #expect(a.hashValue == b.hashValue)
        #expect(a.serialized() == #"{"z":1,"a":2,"m":3}"#)
        #expect(a.object?.keys == ["z", "a", "m"])
        // A repeated key keeps its first place and its last value.
        #expect(try JSON.parse(#"{"k": 1, "j": 0, "k": 2}"#).serialized() == #"{"k":2,"j":0}"#)
    }

    @Test func stringsAndEscapes() throws {
        let text = try JSON.parse(#""quote \" backslash \\ slash \/ \b\f\n\r\t é \u00e9 \ud83d\udc36""#)
        #expect(text == "quote \" backslash \\ slash / \u{8}\u{c}\n\r\t é é 🐶")
        // Written back the way serde_json writes it: only what must be escaped.
        let written = JSON.string("a\"b\\c\nd\u{1}é/🐶").serialized()
        #expect(written == #""a\"b\\c\nd\u0001é/🐶""#)
        #expect(try JSON.parse(written) == .string("a\"b\\c\nd\u{1}é/🐶"))
    }

    @Test("garbage and broken JSON are refused", arguments: [
        "", "not json", "{", "[1,]", "{\"a\" 1}", "{\"a\":1,}", "01", "1.", "-", "1e", "tru", "nul",
        "\"unterminated", "\"bad \\x escape\"", "\"\\ud83d alone\"", "\"\\udc36\"", "\"tab\there\"",
        "1 2", "{} x", "[1e400]",
    ])
    func refusesGarbage(_ text: String) {
        #expect(throws: JSONError.self) { try JSON.parse(text) }
    }

    @Test func nestingIsLimited() throws {
        let ok = String(repeating: "[", count: JSON.maxDepth) + String(repeating: "]", count: JSON.maxDepth)
        #expect(throws: Never.self) { try JSON.parse(ok) }
        let deep = String(repeating: "[", count: JSON.maxDepth + 1) + String(repeating: "]", count: JSON.maxDepth + 1)
        #expect(throws: JSONError.self) { try JSON.parse(deep) }
    }

    @Test func invalidUTF8IsRefused() {
        #expect(throws: JSONError.self) { try JSON.parse([0x22, 0xFF, 0x22]) }
    }

    @Test func prettyPrinting() throws {
        let value: JSON = ["server": "github", "args": [1, "two"], "empty": [:]]
        #expect(value.prettyPrinted() == """
        {
          "server": "github",
          "args": [
            1,
            "two"
          ],
          "empty": {}
        }
        """)
    }

    @Test func objectEditing() {
        var object: JSON.Object = ["a": 1, "b": 2]
        object["c"] = 3
        object["a"] = nil
        object["b"] = 20
        #expect(object.keys == ["b", "c"])
        #expect(JSON.object(object).serialized() == #"{"b":20,"c":3}"#)
    }
}

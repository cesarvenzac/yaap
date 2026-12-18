import Foundation

/// One of Claude's questions (`AskUserQuestion`).
public struct Question: Sendable, Equatable {
    public struct Option: Sendable, Equatable {
        public let label: String
        public let description: String

        public init(label: String, description: String) {
            self.label = label
            self.description = description
        }
    }

    /// The question text. Answers are keyed by it.
    public let text: String
    public let header: String
    public let multiSelect: Bool
    public let options: [Option]

    /// The questions in a question request, in Claude's order. A question
    /// without text can't be answered (answers are keyed by text), so
    /// `Answers.build` never answers a request that has one.
    public static func all(in hook: JSON) -> [Question] {
        (hook["tool_input"]["questions"].array ?? []).map { q in
            Question(
                text: q["question"].string ?? "",
                header: q["header"].string ?? "",
                multiSelect: q["multiSelect"].bool ?? false,
                options: (q["options"].array ?? []).compactMap { o in
                    o["label"].string.map { Option(label: $0, description: o["description"].string ?? "") }
                }
            )
        }
    }
}

/// What you've picked so far for one question.
public struct AnswerDraft: Sendable, Equatable {
    /// Picked option labels.
    public private(set) var picked: Set<String> = []
    /// Single choice only: "Other" is picked instead of an option.
    public private(set) var otherPicked = false
    /// The "Other" text field.
    public var other: String = "" {
        didSet { if !other.isEmpty, !multiSelect { picked = []; otherPicked = true } }
    }

    public let multiSelect: Bool

    public init(multiSelect: Bool) {
        self.multiSelect = multiSelect
    }

    public func isPicked(_ label: String) -> Bool { picked.contains(label) }

    /// Radio button or checkbox for an option.
    public mutating func pick(_ label: String) {
        if multiSelect {
            if picked.contains(label) { picked.remove(label) } else { picked.insert(label) }
        } else {
            picked = [label]
            otherPicked = false
        }
    }

    /// Single choice: the "Other" radio button.
    public mutating func pickOther() {
        guard !multiSelect else { return }
        picked = []
        otherPicked = true
    }

    /// The answer Claude gets, or `nil` while the question is unanswered.
    /// Several picks are the labels in Claude's order joined by ", ", then the
    /// "Other" text.
    public func answer(to question: Question) -> String? {
        let other = self.other.trimmingCharacters(in: .whitespacesAndNewlines)
        if multiSelect {
            var parts = question.options.map(\.label).filter { picked.contains($0) }
            if !other.isEmpty { parts.append(other) }
            return parts.isEmpty ? nil : parts.joined(separator: ", ")
        }
        if otherPicked { return other.isEmpty ? nil : other }
        return question.options.map(\.label).first { picked.contains($0) }
    }
}

public enum Answers {
    /// The `answers` for a decision, keyed by question text, or `nil` until
    /// every question has an answer (the bridge would print nothing).
    public static func build(_ questions: [Question], _ drafts: [AnswerDraft]) -> JSON.Object? {
        guard !questions.isEmpty, questions.count == drafts.count else { return nil }
        var answers = JSON.Object()
        for (question, draft) in zip(questions, drafts) {
            guard !question.text.isEmpty, let answer = draft.answer(to: question) else { return nil }
            answers[question.text] = .string(answer)
        }
        return answers
    }
}

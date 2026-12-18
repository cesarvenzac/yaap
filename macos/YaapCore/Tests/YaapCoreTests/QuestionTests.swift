import Testing
import YaapCore

@Suite("Questions")
struct QuestionTests {
    let hook: JSON = ["tool_name": "AskUserQuestion", "tool_input": ["questions": [
        ["question": "Favourite colour?", "header": "Colour", "multiSelect": false,
         "options": [["label": "Red", "description": "Warm"], ["label": "Green", "description": ""]]],
        ["question": "Which fruits?", "header": "Fruit", "multiSelect": true,
         "options": [["label": "Apple", "description": ""], ["label": "Banana", "description": ""], ["label": "Cherry", "description": ""]]],
    ]]]

    @Test func questionsAreRead() {
        let questions = Question.all(in: hook)
        #expect(questions.count == 2)
        #expect(questions[0].text == "Favourite colour?")
        #expect(questions[0].header == "Colour")
        #expect(!questions[0].multiSelect)
        #expect(questions[0].options == [.init(label: "Red", description: "Warm"), .init(label: "Green", description: "")])
        #expect(questions[1].multiSelect)
    }

    @Test("Send needs every question answered; multi-select joins labels in Claude's order")
    func answers() {
        let questions = Question.all(in: hook)
        var colour = AnswerDraft(multiSelect: false)
        var fruit = AnswerDraft(multiSelect: true)
        #expect(Answers.build(questions, [colour, fruit]) == nil)

        colour.pick("Red")
        colour.pick("Green")
        #expect(Answers.build(questions, [colour, fruit]) == nil)

        fruit.pick("Cherry")
        fruit.pick("Apple")
        #expect(Answers.build(questions, [colour, fruit]) == ["Favourite colour?": "Green", "Which fruits?": "Apple, Cherry"])

        fruit.pick("Apple") // unpick
        fruit.other = "  Mango "
        #expect(Answers.build(questions, [colour, fruit]) == ["Favourite colour?": "Green", "Which fruits?": "Cherry, Mango"])
    }

    @Test("single choice: typing in Other picks Other instead of an option")
    func otherForSingleChoice() {
        let question = Question.all(in: hook)[0]
        var draft = AnswerDraft(multiSelect: false)
        draft.pick("Red")
        draft.other = "Teal"
        #expect(!draft.isPicked("Red"))
        #expect(draft.otherPicked)
        #expect(draft.answer(to: question) == "Teal")
        draft.other = "   "
        #expect(draft.answer(to: question) == nil)
        draft.pick("Green")
        #expect(draft.answer(to: question) == "Green")
        draft.pickOther()
        #expect(draft.answer(to: question) == nil)
    }

    @Test func aQuestionWithoutTextCannotBeAnswered() {
        let questions = Question.all(in: ["tool_input": ["questions": [["options": [["label": "A"]]]]]])
        var draft = AnswerDraft(multiSelect: false)
        draft.pick("A")
        #expect(Answers.build(questions, [draft]) == nil)
        #expect(Answers.build([], []) == nil)
    }
}

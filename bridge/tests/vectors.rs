//! The shared test vectors in protocol/vectors/, which the native apps also
//! run. If the Rust reference disagrees with a vector, one of them is wrong.

use serde_json::{json, Value};
use yaap_bridge::cards::{settles, Settled};
use yaap_bridge::protocol::{always_allow_options, describe_always_allow};

fn vectors(name: &str) -> Value {
    let path = format!("{}/../protocol/vectors/{name}", env!("CARGO_MANIFEST_DIR"));
    serde_json::from_str(&std::fs::read_to_string(path).unwrap()).unwrap()
}

#[test]
fn settles_vectors() {
    let file = vectors("settles.json");
    let cases = file["cases"].as_array().unwrap();
    assert!(cases.len() >= 15);
    for case in cases {
        let got = settles(
            &case["request"],
            case["requestSentAt"].as_u64().unwrap(),
            &case["event"],
            case["eventSentAt"].as_u64().unwrap(),
        );
        let got = match got {
            Some(Settled::ToolRan) => json!("toolRan"),
            Some(Settled::SessionMovedOn) => json!("sessionMovedOn"),
            Some(Settled::SessionIdle) => json!("sessionIdle"),
            None => Value::Null,
        };
        assert_eq!(got, case["settles"], "{}", case["name"]);
    }
}

#[test]
fn always_allow_vectors() {
    let file = vectors("always-allow.json");
    for case in file["cases"].as_array().unwrap() {
        let hook = json!({"permission_suggestions": case["permission_suggestions"]});
        let options = always_allow_options(&hook);
        let expected = case["options"].as_array().unwrap();
        assert_eq!(options.len(), expected.len(), "{}", case["name"]);
        for (option, want) in options.iter().zip(expected) {
            assert_eq!(option, &want["option"], "{}", case["name"]);
            assert_eq!(describe_always_allow(option), want["text"], "{}", case["name"]);
        }
    }
}

// SPDX-License-Identifier: Apache-2.0
#[test]
fn test_project_latest() {
    let text = std::fs::read_to_string("../../examples/project-latest.nqon").unwrap();
    let v = nqon::parse(&text).unwrap();
    assert_eq!(v.get("name").and_then(|x| x.as_str()), Some("demo"));
    assert_eq!(v.get("version").and_then(|x| x.as_str()), Some(">"));
    assert_eq!(v.get("private").and_then(|x| x.as_bool()), Some(true));
    assert_eq!(v.get("packages").and_then(|p| p.get("forge")).and_then(|x| x.as_str()), Some(">"));
    assert!(nqon::parse("a=1 a=2").is_err());
}

use langlottie_core::{compile, compile_web};
use serde_json::{json, Value};

fn animation(layers: Value) -> Value {
    json!({ "fr": 60, "w": 100, "h": 100, "op": 120, "layers": layers })
}

fn model(source: Value) -> Value {
    serde_json::from_str(&compile(&source.to_string()).unwrap()).unwrap()
}

fn rejects(source: Value, field: &str) {
    let error = compile(&source.to_string()).unwrap_err();
    assert!(
        error.message().contains(field),
        "{error:?} did not identify {field:?}"
    );
}

#[test]
fn reports_invalid_json_and_root_fields() {
    assert!(compile("{").unwrap_err().message().contains("Invalid JSON"));
    rejects(json!([]), "root");
    for key in ["fr", "w", "h", "op"] {
        let mut source = animation(json!([]));
        source[key] = json!(0);
        rejects(source, key);
    }
    let mut source = animation(json!([]));
    source["ip"] = source["op"].clone();
    rejects(source, "greater than");
    rejects(animation(json!({})), "$.layers");
    rejects(
        animation(json!([{"ty":3,"ks":{"p":{"k":[{"llMotion":[]}]}}}])),
        "Reserved compiler field llMotion",
    );
    rejects(animation(json!([null])), "$.layers[0]");
    rejects(animation(json!([{"ty":4,"sr":"1"}])), "$.layers[0].sr");
}

#[test]
fn distinguishes_compiler_keys_from_text_and_handles_json_escapes() {
    for compile in [compile, compile_web] {
        for field in ["llMotion", r"ll\u004dotion", r"\u006c\u006cMotion"] {
            let source = animation(json!([{"ty": 3, "ks": {"p": {"k": [{"reserved": []}]}}}]));
            let invalid = source.to_string().replace("reserved", field);
            assert!(compile(&invalid)
                .unwrap_err()
                .message()
                .contains("Reserved compiler field llMotion"));
        }
        let named = animation(json!([{"ty": 3, "nm": "llMotion"}]));
        let output = compile(&named.to_string()).unwrap();
        assert_eq!(
            serde_json::from_str::<Value>(&output).unwrap()["layers"][0]["nm"],
            "llMotion"
        );
    }
}

#[test]
fn makes_defaults_explicit_without_rounding_frames_or_changing_layer_order() {
    let result = model(json!({
        "fr": 29.97002997002997, "w": 100, "h": 120, "op": 59.85,
        "layers": [
            {"ty": 4, "nm": "Olá", "ip": -1.5, "op": 58.25, "st": 3.5, "sr": -1.5},
            {"ty": 3}
        ]
    }));
    assert_eq!(result["fr"].as_f64(), Some(29.97002997002997));
    assert_eq!(result["op"], 59.85);
    assert_eq!(result["ip"], 0);
    assert_eq!(result["assets"], json!([]));
    assert_eq!(
        result["layers"][0],
        json!({
            "ty": 4, "nm": "Olá", "ip": -1.5, "op": 58.25, "st": 3.5, "sr": -1.5
        })
    );
    assert_eq!(
        result["layers"][1],
        json!({"ty": 3, "ip": 0, "op": 0, "st": 0, "sr": 1})
    );
}

#[test]
fn resolves_forward_and_shared_compositions_and_keeps_image_assets() {
    let image = json!({"id": "i", "p": "data:image/webp;base64,UklGRiIAAABXRUJQVlA4IBYAAAAwAQCdASoBAAEADsD+JaQAA3AAAAAA", "e": 1, "w":1,"h":1});
    let mut source = animation(json!([
        {"ty":0, "refId":"a", "w":100, "h":100},
        {"ty":0, "refId":"b"},
        {"ty":2, "refId":"i"}
    ]));
    source["assets"] = json!([
        {"id":"a", "layers":[{"ty":0, "refId":"b"}]},
        image,
        {"id":"b", "w":8, "h":8, "layers":[{"ty":4}]}
    ]);
    let result: Value = serde_json::from_str(&compile_web(&source.to_string()).unwrap()).unwrap();
    assert_eq!(result["assets"][1], image);
    assert_eq!(result["assets"][0]["layers"][0]["sr"], 1);
    assert_eq!(result["assets"][2]["layers"][0]["ip"], 0);
}

#[test]
fn validates_precomposition_ids_bounds_and_cycles_including_unused_assets() {
    let mut source = animation(json!([{"ty":0,"refId":"a"}]));
    rejects(source.clone(), "$.layers[0].refId");
    source["assets"] = json!([{"id":"a","layers":[]}]);
    rejects(source.clone(), "positive w and h");
    source["assets"] = json!([{"id":"a"}, {"id":"a","layers":[]}]);
    rejects(source, "duplicate id");

    let mut unused = animation(json!([]));
    unused["assets"] = json!([
        {"id":"a","w":1,"h":1,"layers":[{"ty":0,"refId":"b"}]},
        {"id":"b","w":1,"h":1,"layers":[{"ty":0,"refId":"a"}]}
    ]);
    rejects(unused, "acyclic precomposition");
}

#[test]
fn checks_parent_indexes_in_their_own_composition() {
    let mut source = animation(json!([
        {"ty":4,"parent":2}, {"ty":4,"parent":2.0}, {"ty":3,"ind":2}
    ]));
    source["assets"] = json!([{"id":"a","layers":[{"ty":3,"ind":2},{"ty":3,"ind":2}]}]);
    model(source.clone());
    source["assets"][0]["layers"] = json!([{"ty":4,"parent":2}]);
    rejects(source, "$.assets[\"a\"].layers");
    rejects(animation(json!([{"ty":4,"ind":0.5}])), "$.layers[0].ind");
    rejects(
        animation(json!([
            {"ty":4,"parent":2}, {"ty":3,"ind":2}, {"ty":3,"ind":2}
        ])),
        "duplicate ind 2",
    );
    rejects(
        animation(json!([
            {"ty":3,"ind":1,"parent":2}, {"ty":3,"ind":2,"parent":1}
        ])),
        "acyclic layer parent",
    );
}

fn position() -> Value {
    json!({"a":1, "k":[
        {"t":0,"s":[0,0],"to":[0,100],"ti":[0,100]},
        {"t":60,"s":[100,0]}
    ]})
}

#[test]
fn samples_a_cubic_by_distance_and_preserves_the_authored_control_points() {
    let result = model(animation(json!([{"ty":4,"ks":{"p":position()}}])));
    let frames = &result["layers"][0]["ks"]["p"]["k"];
    assert!(frames[1].get("llMotion").is_none());
    assert_eq!(frames[0]["to"], json!([0, 100]));
    let samples = &frames[0]["llMotion"];
    let x = samples[0].as_array().unwrap();
    let y = samples[1].as_array().unwrap();
    assert_eq!((x.len(), y.len()), (151, 151));
    assert_eq!((x[0].as_f64(), x[150].as_f64()), (Some(0.0), Some(100.0)));
    assert!((x[75].as_f64().unwrap() - 50.0).abs() < 1e-9);
    assert!((y[75].as_f64().unwrap() - 75.0).abs() < 1e-9);
    // Uniform parameter steps would put x near 16 at this point.
    assert!(x[38].as_f64().unwrap() < 12.0);
}

#[test]
fn resolves_group_positions_and_omits_unneeded_samples() {
    let mut vertical = position();
    vertical["k"][0]["e"] = json!([0, 200]);
    let mut held = position();
    held["k"][0]["h"] = json!(1);
    let mut linear = position();
    linear["k"][0]["to"] = json!([0, 0]);
    linear["k"][0]["ti"] = json!([0, 0]);
    let result = model(animation(json!([{"ty":4, "shapes":[{"ty":"gr","it":[
        {"ty":"rc","p":vertical,"s":{"k":[4,4]}}, {"ty":"tr","p":held}
    ]},{"ty":"gr","it":[{"ty":"tr","p":linear}]}]}])));
    let items = &result["layers"][0]["shapes"][0]["it"];
    let samples = &items[0]["p"]["k"][0]["llMotion"];
    assert_eq!(samples[0], json!([]));
    assert_eq!(samples[1][150].as_f64(), Some(200.0));
    assert_eq!(items[1]["p"], held);
    assert_eq!(
        result["layers"][0]["shapes"][1]["it"][0]["p"]["k"][0]["llMotion"],
        json!([[], []])
    );
}

#[test]
fn identifies_the_spatial_keyframe_with_incomplete_tangents() {
    let mut p = position();
    p["k"][0]["ti"] = json!([1]);
    rejects(
        animation(json!([{"ty":4,"ks":{"p":p}}])),
        "$.layers[0].ks.p.k[0].ti",
    );
}

#[test]
fn identifies_the_authored_shape_index_in_nested_motion_diagnostics() {
    let mut p = position();
    p["k"][0]["to"] = json!([1]);
    rejects(
        animation(json!([{"ty":4,"shapes":[{"ty":"gr","it":[
            {"ty":"rc","s":{"k":[5,5]}}, {"ty":"tr","p":p}
        ]}]}])),
        "$.layers[0].shapes[0].it[1].p.k[0].to",
    );
}

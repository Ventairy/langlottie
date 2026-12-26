mod common;
use common::{accepts, animation, invalid, unsupported};
use langlottie_core::{compile, compile_web};
use serde_json::json;

#[test]
fn validates_names_only_when_provided() {
    let mut source = animation(json!([{"ty":4, "nm":null, "shapes":[{"ty":"gr","it":[]}]}]));
    accepts(&source);
    source["layers"][0]["shapes"][0]["nm"] = json!(1);
    invalid(&source, "$.layers[0].shapes[0].nm");
    source["layers"][0]["shapes"][0]["nm"] = json!("Group");
    source["layers"][0]["nm"] = json!(false);
    invalid(&source, "$.layers[0].nm");
    source["nm"] = json!([]);
    invalid(&source, "$.nm");
}

#[test]
fn rejects_unknown_layer_types_even_in_unused_assets() {
    invalid(&animation(json!([{}])), "$.layers[0].ty");
    for ty in [1, 6, 13, 99] {
        let mut document = animation(json!([]));
        document["assets"] = json!([{"id":"a","layers":[{"ty":ty}]}]);
        unsupported(&document, r#"$.assets["a"].layers[0].ty"#);
    }
}

#[test]
fn rejects_unsupported_compositing_and_expressions_at_the_source() {
    for (key, value) in [
        ("ddd", json!(1)),
        ("ef", json!([{"ty": 5}])),
        ("hd", json!(true)),
        ("bm", json!(2)),
        ("ao", json!(1)),
        ("mb", json!(1)),
        ("ct", json!(1)),
        ("sy", json!([{"ty": 0}])),
    ] {
        let mut document = animation(json!([{"ty":4}]));
        document["layers"][0][key] = value;
        unsupported(&document, &format!("$.layers[0].{key}"));
    }
    unsupported(
        &animation(json!([{"ty":3, "ks":{"o":{"k": 100, "x":"time * 30"}}}])),
        "$.layers[0].ks.o.x",
    );
    unsupported(
        &animation(json!([{"ty":4, "shapes":[{"ty":"gr","it":[
            {"ty":"tr","p":{"k":[1,2],"x":"[time, 20]"}}
        ]}]}])),
        "$.layers[0].shapes[0].it[0].p.x",
    );
}

#[test]
fn accepts_only_slots_that_preserve_the_authored_value() {
    let mut document = animation(json!([{"ty":4,"ks":{"o":{"a":0,"k":100,"sid":"opacity"}}}]));
    document["slots"] = json!({"opacity":{"p":{"a":0,"k":100}}});
    accepts(&document);
    document["slots"]["opacity"]["p"]["k"] = json!(25);
    unsupported(&document, "$.layers[0].ks.o.sid");
}

#[test]
fn validates_font_tables_before_text_generation() {
    let mut document = animation(json!([]));
    document["fonts"] = json!({});
    invalid(&document, "$.fonts.list");
    document["fonts"]["list"] = json!([{"fName":"Inter","fFamily":1}]);
    invalid(&document, "$.fonts.list[0].fFamily");
    document["fonts"]["list"][0]["fFamily"] = json!("Inter");
    accepts(&document);
}

#[test]
fn accepts_two_dimensional_transforms_and_rejects_animated_anchors_and_depth() {
    accepts(&animation(json!([{"ty":3,"ks":{
        "a":{"k":[0,0,0]}, "s":{"k":[50,50,100]},
        "p":{"s":true,"x":{"k":5},"y":{"a":1,"k":[{"t":0,"s":[4]},{"t":5,"s":[8]}]}}
    }}])));
    for (property, path) in [
        (json!({"p":{"k":[1,2,3]}}), "p.k[2]"),
        (json!({"s":{"k":[10,10,0]}}), "s.k[2]"),
        (
            json!({"p":{"s":true,"x":{"k":4},"y":{"k":3},"z":{"k":0}}}),
            "p.z",
        ),
        (json!({"sk":{"k":1}}), "sk"),
        (json!({"rx":{"k":0}}), "rx"),
        (json!({"a":{"a":1,"k":[{"t":0,"s":[1,2]}]}}), "a"),
    ] {
        unsupported(
            &animation(json!([{"ty":4,"ks":property}])),
            &format!("$.layers[0].ks.{path}"),
        );
    }
}

#[test]
fn diagnoses_malformed_keyframes_before_the_renderer_sees_them() {
    invalid(
        &animation(json!([{"ty":3,"ks":{"p":{"k":[{"t":1,"s":[2,4]}]}}}])),
        "$.layers[0].ks.p.k",
    );
    for (frames, field) in [
        (json!([]), "k"),
        (json!([{"s":[1,2]}]), "k[0].t"),
        (json!([{"t":2,"s":[1,2]}, {"t":2,"s":[2,3]}]), "k[1].t"),
        (json!([{"t":0,"s":[1,2,0]}, {"t":1,"s":[2,3]}]), "k[1].s"),
        (json!([{"t":0,"s":[1,2],"o":{"x":[2],"y":[1]}}]), "k[0].o.x"),
    ] {
        invalid(
            &animation(json!([{"ty":4,"ks":{"p":{"a":1,"k":frames}}}])),
            &format!("$.layers[0].ks.p.{field}"),
        );
    }
}

#[test]
fn requires_a_single_adjacent_alpha_matte_source() {
    for kind in [1, 2] {
        accepts(&animation(json!([{"ty":4,"td":1},{"ty":4,"tt":kind}])));
    }
    for (layers, field) in [
        (json!([{"ty":4,"tt":1}]), "[0].tt"),
        (json!([{"ty":4,"td":1}]), "[0].td"),
        (json!([{"ty":4},{"ty":4,"tt":3}]), "[1].tt"),
        (json!([{"ty":4},{"ty":4,"tt":1,"tp":5}]), "[1].tp"),
        (json!([{"ty":4},{"ty":4,"tt":1},{"ty":4,"tt":2}]), "[2].tt"),
    ] {
        unsupported(&animation(layers), &format!("$.layers{field}"));
    }
}

#[test]
fn accepts_only_static_additive_opaque_masks() {
    let mut document = animation(json!([{"ty":4,"masksProperties":[{
        "mode":"a", "inv":false,
        "pt":{"a":0,"k":{"v":[[0,0],[1,2]],"i":[[0,0],[0,0]],"o":[[0,0],[0,0]],"c":true}}
    }]}]));
    accepts(&document);
    for (field, value) in [
        ("mode", json!("s")),
        ("inv", json!(true)),
        ("x", json!({"k":1})),
        ("f", json!({"k":[1,0]})),
        ("o", json!({"k":90})),
        ("pt", json!({"a":1})),
    ] {
        let mask = &mut document["layers"][0]["masksProperties"][0];
        let original = mask[field].take();
        mask[field] = value;
        unsupported(
            &document,
            &format!("$.layers[0].masksProperties[0].{field}"),
        );
        document["layers"][0]["masksProperties"][0][field] = original;
    }
}

#[test]
fn validates_static_text_boxes_and_rejects_unrendered_text_features() {
    let document = animation(json!([{"ty":5,"t":{"d":{"k":[{"s":{
        "t":"Texto","f":"Inter","s":20,"fc":[0,0,0],"ps":[0,0],"sz":[100,100]
    }}]}}}]));
    accepts(&document);
    let styled = |key: &str, value| {
        let mut source = document.clone();
        source["layers"][0]["t"]["d"]["k"][0]["s"][key] = value;
        source
    };
    for (key, value) in [("ps", json!([4, 0])), ("j", json!(4)), ("sw", json!(2))] {
        unsupported(
            &styled(key, value),
            &format!("$.layers[0].t.d.k[0].s.{key}"),
        );
    }
    for (key, value) in [
        ("sz", json!([0, 100])),
        ("lh", json!(-2)),
        ("tr", json!("10px")),
        ("s", json!(0)),
        ("f", json!(false)),
    ] {
        invalid(
            &styled(key, value),
            &format!("$.layers[0].t.d.k[0].s.{key}"),
        );
    }
    for (key, value) in [
        ("a", json!([{}])),
        ("p", json!({"m":1})),
        ("d", json!({"k":[{},{}]})),
    ] {
        let mut source = document.clone();
        source["layers"][0]["t"][key] = value;
        unsupported(&source, &format!("$.layers[0].t.{key}"));
    }
}

#[test]
fn web_only_extensions_do_not_enable_other_image_sources_or_general_time_remapping() {
    let mut document = animation(json!([{"ty":0,"refId":"a","tm":{
        "a":1,"k":[{"t":0,"s":[2]},{"t":6,"s":[1]}]
    }}]));
    document["assets"] = json!([{"id":"a","w":50,"h":50,"layers":[]}]);
    compile_web(&document.to_string()).unwrap();
    assert!(compile(&document.to_string())
        .unwrap_err()
        .message()
        .contains("$.layers[0].tm"));
    document["layers"][0]["tm"] = json!({"k":0});
    unsupported(&document, "$.layers[0].tm");
    document["layers"] = json!([]);
    for source in ["data:image/png;base64,AA==", "audio.mp3", "external.webp"] {
        document["assets"] = json!([{"id":"image", "w":1,"h":1, "p":source}]);
        unsupported(&document, r#"$.assets["image"].p"#);
    }
}

#[test]
fn diagnoses_the_invalid_field_of_an_embedded_image() {
    let mut source = animation(json!([{"ty": 2, "refId": "photo"}]));
    source["assets"] = json!([{
        "id": "photo", "w": 1, "h": 1,
        "p": "data:image/webp;base64,UklGRiIAAABXRUJQVlA4IBYAAAAwAQCdASoBAAEADsD+JaQAA3AAAAAA"
    }]);
    compile_web(&source.to_string()).unwrap();
    for (field, value) in [("w", json!(0)), ("u", json!("assets/")), ("e", json!(0))] {
        let mut invalid = source.clone();
        invalid["assets"][0][field] = value;
        let error = compile_web(&invalid.to_string()).unwrap_err();
        assert!(
            error
                .message()
                .contains(&format!(r#"$.assets["photo"].{field}"#)),
            "{error}"
        );
    }
}

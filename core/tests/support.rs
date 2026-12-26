mod common;
use serde_json::{json, Value};

fn shapes(items: Value) -> Value {
    common::animation(json!([{"ty":4, "ip":0, "op":30, "shapes":items}]))
}

fn accepts(items: Value) {
    common::accepts(&shapes(items));
}

fn unsupported(items: Value, field: &str) {
    common::unsupported(&shapes(items), &format!("$.layers[0].shapes{field}"));
}

fn invalid(items: Value, field: &str) {
    common::invalid(&shapes(items), &format!("$.layers[0].shapes{field}"));
}

fn motion(from: Value, to: Value) -> Value {
    json!({"a":1, "k":[{"t":0,"s":from}, {"t":30,"s":to}]})
}

#[test]
fn identifies_unknown_shapes_even_inside_groups() {
    for kind in ["gs", "sr", "mm", "rd", "zz", "op", "pb", "tw", "unknown"] {
        unsupported(json!([{"ty":"gr","it":[{"ty":kind}]}]), "[0].it[0].ty");
    }
    invalid(json!([{"ty":"gr","it":[{}]}]), "[0].it[0].ty");
}

#[test]
fn checks_group_and_primitive_transform_capabilities() {
    let point = motion(json!([1, 2]), json!([4, 5]));
    accepts(json!([{"ty":"rc","p":point,"s":point},{"ty":"fl"},{"ty":"tr","p":point}]));
    unsupported(json!([{"ty":"tr"},{"ty":"tr"}]), "[1]");
    unsupported(json!([{"ty":"tr","a":point}]), "[0].a");
    unsupported(json!([{"ty":"tr","sk":{"k":7}}]), "[0].sk");
    unsupported(json!([{"ty":"el","p":point}]), "[0].p");
    unsupported(json!([{"ty":"el","s":point},{"ty":"rc"},{"ty":"fl"}]), "");
    let same_size = motion(json!([2, 1]), json!([2.0, 1.0]));
    accepts(json!([{"ty":"el","s":same_size},{"ty":"rc"},{"ty":"fl"}]));
    invalid(json!([{"ty":"rc","p":{"s":true,"x":{"k":10}}}]), "[0].p.y");
    invalid(json!([{"ty":"el","s":{"k":[12,"abc"]}}]), "[0].s.k");
}

#[test]
fn paths_must_keep_their_topology_and_cannot_morph_while_trimmed() {
    let mut pose = json!({"i":[[0,0]],"o":[[0,0]],"v":[[1,2]],"c":false});
    let start = json!([pose]);
    pose["v"][0][0] = json!(3);
    let path = json!({"ty":"sh", "ks":motion(start.clone(), json!([pose]))});
    accepts(json!([path]));
    let trim = json!({"ty":"tm","s":{"k":0},"e":{"k":100},"o":{"k":0}});
    unsupported(json!([path, trim]), "[1]");
    unsupported(json!([{"ty":"el","d":3},trim]), "[0].d");
    unsupported(json!([trim, trim]), "[1]");
    pose["c"] = json!(true);
    unsupported(
        json!([{"ty":"sh","ks":motion(start,json!([pose]))}]),
        "[0].ks.k[1]",
    );
    pose["v"] = json!([]);
    invalid(json!([{"ty":"sh","ks":{"k":pose}}]), "[0].ks.k");
}

#[test]
fn accepts_only_fixed_translated_rectangle_repeaters() {
    let mut items = json!([
        {"ty":"rc"},{"ty":"fl"},
        {"ty":"rp","m":1,"c":{"k":64},"tr":{"p":{"k":[2,1]},"so":{"k":100},"eo":{"k":10}}},
        {"ty":"tr","r":motion(json!([0]),json!([90]))}
    ]);
    accepts(items.clone());
    items[2]["c"]["k"] = json!(65);
    unsupported(items.clone(), "[2].c");
    items[2]["c"]["k"] = json!(2);
    items[2]["tr"]["r"] = json!({"k":12});
    unsupported(items.clone(), "[2]");
    items[0]["ty"] = json!("el");
    items[2]["tr"]["r"]["k"] = json!(0);
    unsupported(items, "[2]");
}

#[test]
fn stroke_dash_lengths_are_fixed_but_offsets_can_move() {
    let mut stroke = json!({
        "ty":"st","d":[{"n":"d","v":{"k":2}},{"n":"o","v":motion(json!([0]),json!([2]))}]
    });
    accepts(json!([stroke]));
    stroke["d"][0]["v"]["k"] = json!(1e308);
    unsupported(json!([stroke]), "[0].d");
    stroke["d"][0]["v"] = motion(json!([3]), json!([5]));
    unsupported(json!([stroke]), "[0].d[0]");
    stroke["d"][0]["v"] = json!({"k":0});
    unsupported(json!([stroke]), "[0].d[0]");
}

#[test]
fn gradient_colors_may_move_but_stops_and_endpoints_must_stay_fixed() {
    let colors = motion(
        json!([0, 1, 0, 0, 1, 0, 0, 1, 0.5, 0]),
        json!([0, 1, 1, 0, 1, 1, 0, 1, 0.5, 1]),
    );
    let mut fill = json!({"ty":"gf","t":2,"s":{"k":[0,0]},"e":{"k":[16,0]},"g":{"p":2,"k":colors}});
    accepts(json!([fill]));
    fill["g"]["k"]["k"][1]["s"][8] = json!(0.8);
    unsupported(json!([fill]), "[0].g.k.k[1].s");
    fill["g"]["k"]["k"][1]["s"][8] = json!(0.5);
    fill["h"] = json!({"k":40});
    unsupported(json!([fill]), "[0].h");
    fill["h"]["k"] = json!(0);
    fill["s"] = motion(json!([0, 0]), json!([1, 0]));
    unsupported(json!([fill]), "[0].s");
}

#[test]
fn rejects_lossy_paint_flattening() {
    let a = json!({"ty":"gr","it":[{"ty":"rc"},{"ty":"tr","p":motion(json!([1,2]),json!([3,4]))}]});
    let b = json!({"ty":"gr","it":[{"ty":"rc"}]});
    unsupported(json!([a,b,{"ty":"fl"}]), "");
    unsupported(
        json!([{"ty":"gr","it":[
            {"ty":"rc"},{"ty":"fl"},{"ty":"st","w":{"k":1}},{"ty":"tr","o":{"k":50}}
        ]}]),
        "[0].it",
    );
}

#[test]
fn requires_shared_easing_for_animated_color_channels() {
    let mut color = motion(json!([0, 0, 0]), json!([1, 1, 1]));
    color["k"][0]["o"] = json!({"x":[0.1,0.1,0.1],"y":[0.5,0.5,0.5]});
    accepts(json!([{"ty":"fl","c":color}]));
    color["k"][0]["o"]["y"][1] = json!(0.75);
    unsupported(json!([{"ty":"fl","c":color}]), "[0].c.k[0].o.y");
}

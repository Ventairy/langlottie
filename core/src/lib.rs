//! Build-time Lottie front end shared by the platform generators.
//!
//! The IR keeps Lottie's compact property names and authored layer order. It
//! resolves the composition graph, makes frame timing explicit and precomputes
//! spatial paths. A backend can read the normalized properties without
//! rebuilding the source graph or rediscovering the meaning of a missing field.

mod abi;
mod error;
mod graph;
mod layers;
mod motion;
mod support;

pub use error::{CompileError, CompileResult};
use serde_json::{Map, Value};

type Object = Map<String, Value>;

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(crate) enum Target {
    Dart,
    Web,
}

/// Return a normalized composition or a diagnostic identifying the source field.
pub fn compile(source: &str) -> CompileResult<String> {
    serialize(source, Target::Dart)
}

/// Validate against the web target, which also draws embedded WebP layers
/// and supports keyframed time remapping on nested compositions.
pub fn compile_web(source: &str) -> CompileResult<String> {
    serialize(source, Target::Web)
}

fn serialize(source: &str, target: Target) -> CompileResult<String> {
    serde_json::to_string(&normalize(source, target)?)
        .map_err(|error| CompileError::Invalid(error.to_string()))
}

fn normalize(source: &str, target: Target) -> CompileResult<Value> {
    let mut document: Value =
        serde_json::from_str(source).map_err(|error| format!("Invalid JSON at $: {error}"))?;
    // Most files cannot contain this compiler-only key. Check the parsed tree
    // when it could occur literally or through JSON's Unicode escapes.
    if source.contains("llMotion") || source.contains("\\u") {
        reject_internal_data(&document)?;
    }
    prepare(&mut document)?;
    layers::validate(&document, target)?;
    Ok(document)
}

fn prepare(document: &mut Value) -> Result<(), String> {
    let root = document
        .as_object_mut()
        .ok_or("Expected the Lottie file root to be a JSON object.")?;
    for key in ["fr", "w", "h"] {
        required_positive(root, key)?;
    }
    let start = timing(root, "ip", 0, "$")?;
    let end = required_positive(root, "op")?;
    if end <= start {
        return Err(format!(
            "Expected Lottie \"op\" ({end}) to be greater than \"ip\" ({start})."
        ));
    }

    let assets = list(root, "assets", "$")?;
    let compositions = graph::compositions(assets)?;
    let mut references = Vec::with_capacity(assets.len());
    for asset in assets {
        let id = &asset["id"];
        let path = format!("$.assets[{id}]");
        references.push(if let Some(layers) = asset.get_mut("layers") {
            let layers = array(layers, "layers", &path)?;
            prepare_layers(layers, &format!("{path}.layers"), &compositions)?
        } else {
            vec![]
        });
    }
    graph::validate_references(&references, &root["assets"])?;

    prepare_layers(list(root, "layers", "$")?, "$.layers", &compositions)?;
    Ok(())
}

fn reject_internal_data(value: &Value) -> Result<(), String> {
    match value {
        Value::Object(node) if node.contains_key("llMotion") => {
            Err("Reserved compiler field llMotion in source document.".into())
        }
        Value::Object(node) => node.values().try_for_each(reject_internal_data),
        Value::Array(items) => items.iter().try_for_each(reject_internal_data),
        _ => Ok(()),
    }
}

fn prepare_layers(
    layers: &mut [Value],
    path: &str,
    compositions: &graph::Compositions,
) -> Result<Vec<usize>, String> {
    let mut parents = graph::Parents::default();
    let mut references = vec![];
    for (index, raw) in layers.iter_mut().enumerate() {
        let location = format!("{path}[{index}]");
        let layer = raw
            .as_object_mut()
            .ok_or_else(|| format!("Expected an object at {location}."))?;
        parents.register(layer, &location)?;
        if layer.get("ty").and_then(Value::as_i64) == Some(0) {
            references.push(graph::resolve(layer, &location, compositions)?);
        }
        for (key, default) in [("ip", 0), ("op", 0), ("st", 0), ("sr", 1)] {
            timing(layer, key, default, &location)?;
        }
        motion::prepare(layer, &location)?;
    }
    parents.validate(path)?;
    Ok(references)
}

fn required_positive(object: &Object, key: &str) -> Result<f64, String> {
    object
        .get(key)
        .and_then(Value::as_f64)
        .filter(|n| *n > 0.0)
        .ok_or_else(|| format!("Expected Lottie \"{key}\" to be a positive number."))
}

fn timing(layer: &mut Object, key: &str, default: i32, path: &str) -> Result<f64, String> {
    let value = layer.entry(key).or_insert(Value::Null);
    if value.is_null() {
        *value = Value::from(default);
    }
    value
        .as_f64()
        .ok_or_else(|| format!("Expected a number at {path}.{key}."))
}

fn list<'a>(object: &'a mut Object, key: &str, path: &str) -> Result<&'a mut [Value], String> {
    array(object.entry(key).or_insert(Value::Null), key, path)
}

fn array<'a>(raw: &'a mut Value, key: &str, path: &str) -> Result<&'a mut [Value], String> {
    if raw.is_null() {
        *raw = Value::Array(vec![]);
    }
    match raw {
        Value::Array(items) => Ok(items),
        _ => Err(format!("Expected a list at {path}.{key}.")),
    }
}

//! Global constraints on effects, expressions and timing apply to properties
//! at any depth, including paints and precompositions.

use super::properties::{animated, components, empty, inactive, keyframes, name, terminal_pose};
use crate::{CompileError, CompileResult};
use serde_json::Value;

pub(crate) fn validate_tree(node: &Value, path: &str, slots: &Value) -> CompileResult<()> {
    let Some(object) = node.as_object() else {
        return Ok(());
    };
    name(node, path)?;
    if node["x"].is_string() {
        return Err(CompileError::Unsupported(format!(
            "Expressions at {path}.x."
        )));
    }
    if !node["sid"].is_null() {
        // Some exporters repeat the authored color as a slot default. Any
        // replacement that would change the artwork needs renderer support.
        let id = node["sid"]
            .as_str()
            .ok_or_else(|| format!("Expected a slot id at {path}.sid."))?;
        let replacement = slots[id]["p"].as_object();
        if !replacement.is_some_and(|fields| fields.iter().all(|(k, v)| node.get(k) == Some(v))) {
            return Err(CompileError::Unsupported(format!(
                "slot override at {path}.sid."
            )));
        }
    }
    for (key, name) in [
        ("ddd", "3D layers"),
        ("hd", "hidden artwork"),
        ("bm", "blend modes"),
        ("ao", "auto-orientation"),
    ] {
        if !inactive(&node[key]) {
            return Err(CompileError::Unsupported(format!(
                "{name} at {path}.{key}."
            )));
        }
    }
    if !empty(&node["ef"]) {
        return Err(CompileError::Unsupported(format!("effects at {path}.ef.")));
    }
    if !node["k"].is_null() {
        if animated(node) {
            timeline(&node["k"], path)?;
        } else if !node["a"].is_null() && node["a"] != 0 {
            return Err(CompileError::Invalid(format!(
                "Expected the animation flag at {path}.a to be 0 or 1."
            )));
        } else if node["k"][0].is_object() && !node["k"][0]["s"]["t"].is_string() {
            // A static text document still stores its style in one keyframe.
            return Err(CompileError::Invalid(format!(
                "Expected a static property at {path}.k."
            )));
        }
    }
    for (name, value) in object {
        if value.is_object() {
            validate_tree(value, &format!("{path}.{name}"), slots)?;
        } else if let Some(items) = value.as_array() {
            // Numeric vectors, path points and precomputed motion samples have no properties.
            if !items.first().is_some_and(Value::is_object) {
                continue;
            }
            for (i, item) in items.iter().enumerate() {
                validate_tree(item, &format!("{path}.{name}[{i}]"), slots)?;
            }
        }
    }
    Ok(())
}

fn timeline(raw: &Value, path: &str) -> CompileResult<()> {
    let frames = keyframes(raw, path)?;
    let mut previous_time = f64::NEG_INFINITY;
    for (index, frame) in frames.iter().enumerate() {
        let location = format!("{path}.k[{index}]");
        previous_time = frame["t"]
            .as_f64()
            .filter(|t| *t > previous_time)
            .ok_or_else(|| format!("Expected increasing keyframe times at {location}.t."))?;
        if frame["s"].is_null() && !terminal_pose(frames, index) {
            return Err(CompileError::Invalid(format!(
                "Expected a keyframe value at {location}.s."
            )));
        }
        if !inactive(&frame["h"]) && frame["h"] != 1 {
            return Err(CompileError::Invalid(format!(
                "Expected a hold flag at {location}.h."
            )));
        }
        for key in ["o", "i"] {
            if !frame[key].is_null() {
                easing(&frame[key], &format!("{location}.{key}"))?;
            }
        }
    }
    Ok(())
}

fn easing(handle: &Value, path: &str) -> CompileResult<()> {
    for axis in ["x", "y"] {
        let value = &handle[axis];
        let channels = components(value);
        if channels.is_empty()
            || !channels.iter().all(|v| {
                v.as_f64()
                    .is_some_and(|n| axis == "y" || (0.0..=1.0).contains(&n))
            })
        {
            return Err(CompileError::Invalid(format!(
                "Expected a valid easing handle at {path}.{axis}."
            )));
        }
    }
    Ok(())
}

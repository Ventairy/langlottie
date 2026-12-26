//! Numeric values, split positions and static-versus-changing tracks shared
//! by layer transforms, groups, geometry and paint.

use crate::{CompileError, CompileResult};
use serde_json::Value;
use Numeric::{Point, Scalar, Scale};

#[derive(Clone, Copy, Eq, PartialEq)]
pub(crate) enum Numeric {
    Scalar,
    Point,
    Scale,
}

pub(crate) fn name(node: &Value, path: &str) -> CompileResult<()> {
    if !node["nm"].is_null() && !node["nm"].is_string() {
        return Err(CompileError::Invalid(format!(
            "Expected a string at {path}.nm."
        )));
    }
    Ok(())
}

pub(crate) fn components(value: &Value) -> &[Value] {
    value
        .as_array()
        .map_or(std::slice::from_ref(value), Vec::as_slice)
}

pub(crate) fn inactive(value: &Value) -> bool {
    value.is_null() || value == false || value.as_f64() == Some(0.0)
}

pub(crate) fn empty(value: &Value) -> bool {
    value.is_null() || value.as_array().is_some_and(Vec::is_empty)
}

pub(super) fn keyframes<'a>(raw: &'a Value, path: &str) -> CompileResult<&'a [Value]> {
    raw.as_array()
        .filter(|keys| !keys.is_empty())
        .map(Vec::as_slice)
        .ok_or_else(|| CompileError::Invalid(format!("Expected keyframes at {path}.k.")))
}

// A path may end on a timestamp alone when the previous key holds or names its endpoint.
pub(super) fn terminal_pose(frames: &[Value], index: usize) -> bool {
    index > 0
        && index + 1 == frames.len()
        && (!frames[index - 1]["e"].is_null() || frames[index - 1]["h"] == 1)
}

pub(super) fn position(property: &Value, path: &str) -> CompileResult<()> {
    if !split(property) {
        return numeric(property, path, Point);
    }
    if !property["z"].is_null() {
        return Err(CompileError::Unsupported(format!(
            "3D position at {path}.z."
        )));
    }
    for axis in ["x", "y"] {
        numeric(&property[axis], &format!("{path}.{axis}"), Scalar)?;
    }
    Ok(())
}

// Many 2D exporters include an inert third coordinate in positions and scales.
pub(crate) fn numeric(property: &Value, path: &str, kind: Numeric) -> CompileResult<()> {
    let is_animated = animated(property);
    let mut width = None;
    let mut check = |value: &Value, location: &str| {
        if is_animated && !value.is_array() {
            return Err(CompileError::Invalid(format!(
                "Expected a keyframe value array at {location}."
            )));
        }
        let components = components(value);
        let expected = match kind {
            Scalar => 1..=1,
            Point | Scale => 2..=3,
        };
        if !expected.contains(&components.len()) {
            let expected = if kind == Scalar {
                "one number"
            } else {
                "two coordinates"
            };
            return Err(CompileError::Invalid(format!(
                "Expected {expected} at {location}."
            )));
        }
        if let Some(index) = components.iter().position(|part| !part.is_number()) {
            let field = if value.is_array() {
                format!("{location}[{index}]")
            } else {
                location.to_owned()
            };
            return Err(CompileError::Invalid(format!(
                "Expected a number at {field}."
            )));
        }
        if components.len() == 3 {
            let neutral = if kind == Scale { 100.0 } else { 0.0 };
            if components[2].as_f64() != Some(neutral) {
                return Err(CompileError::Unsupported(format!(
                    "3D transform at {location}[2]."
                )));
            }
        }
        if *width.get_or_insert(components.len()) != components.len() {
            return Err(CompileError::Invalid(format!(
                "Inconsistent keyframe dimensions at {location}."
            )));
        }
        Ok(())
    };
    if is_animated {
        let frames = keyframes(&property["k"], path)?;
        for (i, frame) in frames.iter().enumerate() {
            check(&frame["s"], &format!("{path}.k[{i}].s"))?;
            if !frame["e"].is_null() {
                check(&frame["e"], &format!("{path}.k[{i}].e"))?;
            }
        }
    } else {
        check(&property["k"], &format!("{path}.k"))?;
    }
    Ok(())
}

pub(super) fn optional(item: &Value, key: &str, path: &str, kind: Numeric) -> CompileResult<()> {
    if let Some(raw) = item.get(key) {
        numeric(raw, &format!("{path}.{key}"), kind)?;
    }
    Ok(())
}

pub(super) fn animated(property: &Value) -> bool {
    property["a"] == 1
}

fn split(property: &Value) -> bool {
    property["s"] == true || property["s"] == 1
}

pub(super) fn fixed(property: &Value, path: &str) -> CompileResult<()> {
    if animated(property) || split(property) {
        return Err(CompileError::Unsupported(format!(
            "{path} must be a fixed property."
        )));
    }
    Ok(())
}

pub(super) fn scalar(property: &Value, default: f64) -> f64 {
    let k = &property["k"];
    k.as_f64().or_else(|| k[0].as_f64()).unwrap_or(default)
}

pub(super) fn scaled(transform: &Value) -> bool {
    let scale = &transform["s"];
    let value = if animated(scale) {
        &scale["k"][0]["s"]
    } else {
        &scale["k"]
    };
    changing(scale) || (0..2).any(|i| value[i].as_f64().is_some_and(|n| n != 100.0))
}

// JSON distinguishes `1` and `1.0`, but they are the same coordinate.
pub(super) fn same_coordinates(a: &Value, b: &Value) -> bool {
    match (a, b) {
        (Value::Array(a), Value::Array(b)) => {
            a.len() == b.len() && a.iter().zip(b).all(|(a, b)| same_coordinates(a, b))
        }
        _ => a.as_f64() == b.as_f64(),
    }
}

// Some exports retain identical keyframes. A constant track is safe wherever
// paint ownership depends on whether the geometry actually moves.
pub(super) fn changing(property: &Value) -> bool {
    if split(property) {
        return changing(&property["x"]) || changing(&property["y"]);
    }
    if !animated(property) {
        return false;
    }
    let Some(keys) = property["k"].as_array() else {
        return false;
    };
    let first = &property["k"][0]["s"];
    keys.iter().any(|key| {
        ["s", "e"]
            .iter()
            .any(|field| key.get(field).is_some_and(|v| !same_coordinates(v, first)))
            || ["to", "ti"].iter().any(|field| {
                key[field]
                    .as_array()
                    .is_some_and(|values| values.iter().any(|v| v.as_f64() != Some(0.0)))
            })
    })
}

pub(super) fn mode(item: &Value, key: &str, allowed: &[u64], path: &str) -> CompileResult<()> {
    let Some(value) = item.get(key) else {
        return Ok(());
    };
    if !value.as_u64().is_some_and(|n| allowed.contains(&n)) {
        return Err(CompileError::Unsupported(format!(
            "{path}.{key} must be one of {allowed:?}."
        )));
    }
    Ok(())
}

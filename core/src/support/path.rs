use super::properties::{animated, keyframes, same_coordinates, terminal_pose};
use crate::{CompileError, CompileResult};
use serde_json::Value;

pub(crate) fn geometry(pose: &Value, path: &str) -> CompileResult<()> {
    for field in ["v", "i", "o"] {
        let vertices = pose[field]
            .as_array()
            .ok_or_else(|| format!("Expected points at {path}.{field}."))?;
        if vertices.is_empty() || Some(vertices.len()) != pose["v"].as_array().map(Vec::len) {
            return Err(CompileError::Invalid(format!(
                "Expected matching non-empty vertex and tangent lists at {path}."
            )));
        }
        for (index, vertex) in vertices.iter().enumerate() {
            if vertex.as_array().map(Vec::len) != Some(2) {
                return Err(CompileError::Invalid(format!(
                    "Expected a two-coordinate point at {path}.{field}[{index}]."
                )));
            }
            for axis in 0..2 {
                if !vertex[axis].is_number() {
                    return Err(CompileError::Invalid(format!(
                        "Expected a finite number at {path}.{field}[{index}][{axis}]."
                    )));
                }
            }
        }
    }
    if pose.get("c").is_some_and(|closed| !closed.is_boolean()) {
        return Err(CompileError::Invalid(format!(
            "Expected a boolean at {path}.c."
        )));
    }
    Ok(())
}

/// Return whether the actual path geometry changes across keyframes.
pub(super) fn validate(property: &Value, path: &str) -> CompileResult<bool> {
    if !animated(property) {
        geometry(&property["k"], &format!("{path}.k"))?;
        return Ok(false);
    }
    let frames = keyframes(&property["k"], path)?;
    let first = &frames[0]["s"][0];
    let mut changes = false;
    for (index, key) in frames.iter().enumerate() {
        for field in ["s", "e"] {
            if key[field].is_null() {
                if field == "e" || terminal_pose(frames, index) {
                    continue;
                }
                return Err(CompileError::Invalid(format!(
                    "Expected a path pose at {path}.k[{index}].s."
                )));
            }
            if key[field].as_array().map(Vec::len) != Some(1) {
                return Err(CompileError::Invalid(format!(
                    "Expected a single path pose at {path}.k[{index}].{field}."
                )));
            }
            let pose = &key[field][0];
            geometry(pose, &format!("{path}.k[{index}].{field}[0]"))?;
            if first["v"].as_array().map(Vec::len) != pose["v"].as_array().map(Vec::len)
                || (first["c"] == true) != (pose["c"] == true)
            {
                return Err(CompileError::Unsupported(format!(
                    "{path}.k[{index}].{field} changes the vertex count or whether the path is closed."
                )));
            }
            changes |= ["v", "i", "o"]
                .iter()
                .any(|f| !same_coordinates(&first[f], &pose[f]));
        }
    }
    Ok(changes)
}

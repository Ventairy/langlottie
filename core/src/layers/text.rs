//! Only a single static text document can be rendered by both generators.

use super::list;
use crate::support::properties::{empty, inactive};
use crate::{CompileError, CompileResult};
use serde_json::Value;

pub(super) fn fonts(raw: &Value) -> CompileResult<()> {
    let fonts = raw.as_array().ok_or("Expected an array at $.fonts.list.")?;
    for (index, font) in fonts.iter().enumerate() {
        for key in ["fName", "fFamily", "fStyle"] {
            if !font[key].is_string() && !(key == "fStyle" && font[key].is_null()) {
                return Err(CompileError::Invalid(format!(
                    "Expected a string at $.fonts.list[{index}].{key}."
                )));
            }
        }
    }
    Ok(())
}

pub(super) fn validate(text: &Value, path: &str) -> CompileResult<()> {
    let frames = list(&text["d"]["k"], &format!("{path}.d.k"))?;
    if frames.len() != 1 {
        return Err(CompileError::Unsupported(format!(
            "expected one static text document at {path}.d.k."
        )));
    }
    if !empty(&text["a"]) {
        return Err(CompileError::Unsupported(format!(
            "text animators at {path}.a."
        )));
    }
    if !text["p"]["m"].is_null() {
        return Err(CompileError::Unsupported(format!(
            "text on a path at {path}.p.m."
        )));
    }
    let style = &frames[0]["s"];
    let path = format!("{path}.d.k[0].s");
    for key in ["t", "f"] {
        if !style[key].is_string() {
            return Err(CompileError::Invalid(format!(
                "Expected a string at {path}.{key}."
            )));
        }
    }
    if !style["s"].as_f64().is_some_and(|s| s > 0.0) {
        return Err(CompileError::Invalid(format!(
            "Expected a positive font size at {path}.s."
        )));
    }
    if !style["j"].is_null() && !matches!(style["j"].as_u64(), Some(0..=2)) {
        return Err(CompileError::Unsupported(format!(
            "text alignment at {path}.j."
        )));
    }
    if !style["lh"].is_null() && !style["lh"].as_f64().is_some_and(|height| height > 0.0) {
        return Err(CompileError::Invalid(format!(
            "Expected a positive line height at {path}.lh."
        )));
    }
    if !style["tr"].is_null() && !style["tr"].is_number() {
        return Err(CompileError::Invalid(format!(
            "Expected numeric tracking at {path}.tr."
        )));
    }
    for key in ["sw", "ls", "ca"] {
        if !inactive(&style[key]) {
            return Err(CompileError::Unsupported(format!(
                "text styling at {path}.{key}."
            )));
        }
    }
    for (key, width) in [("fc", 3..=4), ("sz", 2..=2), ("ps", 2..=2)] {
        if key != "fc" && style[key].is_null() {
            continue;
        }
        let values = list(&style[key], &format!("{path}.{key}"))?;
        if !width.contains(&values.len()) || !values.iter().all(Value::is_number) {
            return Err(CompileError::Invalid(format!(
                "Expected numeric components at {path}.{key}."
            )));
        }
        if key == "sz" && !values.iter().all(|v| v.as_f64().is_some_and(|n| n > 0.0)) {
            return Err(CompileError::Invalid(format!(
                "Expected positive paragraph bounds at {path}.sz."
            )));
        }
        if key == "ps" && !values.iter().all(inactive) {
            return Err(CompileError::Unsupported(format!(
                "paragraph offset at {path}.ps."
            )));
        }
    }
    Ok(())
}

//! Adjacent alpha mattes and static additive paths are separate masking mechanisms.

use super::list;
use crate::support::{
    geometry,
    properties::{components, empty, inactive},
};
use crate::{CompileError, CompileResult};
use serde_json::Value;

pub(super) fn matte(layers: &[Value], index: usize, path: &str) -> CompileResult<()> {
    let layer = &layers[index];
    if !layer["tp"].is_null() {
        return Err(CompileError::Unsupported(format!(
            "non-adjacent matte reference at {path}.tp."
        )));
    }
    if !inactive(&layer["tt"]) {
        if !matches!(layer["tt"].as_u64(), Some(1 | 2)) {
            return Err(CompileError::Unsupported(format!(
                "only alpha and inverted-alpha mattes at {path}.tt."
            )));
        }
        if index == 0 || !inactive(&layers[index - 1]["tt"]) {
            return Err(CompileError::Unsupported(format!(
                "expected a preceding unmasked matte layer at {path}.tt."
            )));
        }
    }
    if !inactive(&layer["td"])
        && (layer["td"] != 1
            || !layers
                .get(index + 1)
                .is_some_and(|next| !inactive(&next["tt"])))
    {
        return Err(CompileError::Unsupported(format!(
            "expected an adjacent masked layer at {path}.td."
        )));
    }
    Ok(())
}

pub(super) fn masks(layer: &Value, path: &str) -> CompileResult<()> {
    let path = format!("{path}.masksProperties");
    if !inactive(&layer["hasMask"]) && empty(&layer["masksProperties"]) {
        return Err(CompileError::Invalid(format!(
            "Expected mask definitions at {path}."
        )));
    }
    for (index, mask) in list(&layer["masksProperties"], &path)?.iter().enumerate() {
        let location = format!("{path}[{index}]");
        if !mask["mode"].is_null() && mask["mode"] != "a" {
            return Err(CompileError::Unsupported(format!(
                "only additive masks at {location}.mode."
            )));
        }
        if !inactive(&mask["inv"]) {
            return Err(CompileError::Unsupported(format!(
                "inverted mask at {location}.inv."
            )));
        }
        let shape = &mask["pt"];
        if shape["a"] == 1 || shape["k"].is_array() {
            return Err(CompileError::Unsupported(format!(
                "animated mask path at {location}.pt."
            )));
        }
        geometry(&shape["k"], &format!("{location}.pt.k"))?;
        for (key, name, required) in [
            ("o", "opacity", 100.0),
            ("x", "expansion", 0.0),
            ("f", "feather", 0.0),
        ] {
            if mask[key].is_null() {
                continue;
            }
            let value = &mask[key]["k"];
            let parts = components(value);
            if mask[key]["a"] == 1
                || parts.is_empty()
                || parts.iter().any(|v| v.as_f64() != Some(required))
            {
                return Err(CompileError::Unsupported(format!(
                    "mask {name} at {location}.{key} must remain {required}."
                )));
            }
        }
    }
    Ok(())
}

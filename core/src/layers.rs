//! Validate each composition against the capabilities of the selected target.
//! Layer references, timing and graph cycles have already been checked.

mod masking;
mod text;

use crate::support::{
    self,
    properties::{empty, inactive, name, numeric, Numeric::Scalar},
    Transform,
};
use crate::{CompileError, CompileResult, Target};
use serde_json::Value;
use std::collections::HashSet;

pub(crate) fn validate(model: &Value, target: Target) -> CompileResult<()> {
    name(model, "$")?;
    if !inactive(&model["ddd"]) {
        return Err(CompileError::Unsupported("3D composition at $.ddd.".into()));
    }
    for key in ["segments", "chars", "ef"] {
        if !empty(&model[key]) {
            return Err(CompileError::Unsupported(format!(
                "composition {key} at $.{key}."
            )));
        }
    }
    if !model["fonts"].is_null() {
        text::fonts(&model["fonts"]["list"])?;
    }
    let assets = list(&model["assets"], "$.assets")?;
    let context = Context {
        target,
        image_ids: validate_assets(assets, target)?,
        slots: &model["slots"],
    };
    context.composition(&model["layers"], "$.layers")?;
    for asset in assets {
        if !asset["layers"].is_null() {
            context.composition(
                &asset["layers"],
                &format!("$.assets[{}].layers", asset["id"]),
            )?;
        }
    }
    Ok(())
}

fn validate_assets(assets: &[Value], target: Target) -> CompileResult<HashSet<&str>> {
    let mut images = HashSet::new();
    for asset in assets {
        let location = format!("$.assets[{}]", asset["id"]);
        name(asset, &location)?;
        if !asset["sid"].is_null() {
            return Err(CompileError::Unsupported(format!(
                "asset slot at {location}.sid."
            )));
        }
        if !asset["p"].is_null() {
            embedded_webp(asset, &location, target)?;
            if let Some(id) = asset["id"].as_str() {
                images.insert(id);
            }
        } else if asset["layers"].is_null() {
            return Err(CompileError::Unsupported(format!("asset at {location}.")));
        }
    }

    Ok(images)
}

fn embedded_webp(asset: &Value, path: &str, target: Target) -> CompileResult<()> {
    let embedded = asset["p"]
        .as_str()
        .is_some_and(|url| url.starts_with("data:image/webp;base64,"));
    if target != Target::Web || !embedded {
        return Err(CompileError::Unsupported(format!(
            "only the web target accepts embedded WebP images at {path}.p."
        )));
    }
    for (key, supported) in [
        ("layers", asset["layers"].is_null()),
        ("u", asset["u"].is_null() || asset["u"] == ""),
        ("e", asset["e"].is_null() || asset["e"] == 1),
    ] {
        if !supported {
            return Err(CompileError::Unsupported(format!(
                "image property at {path}.{key}."
            )));
        }
    }
    for key in ["w", "h"] {
        if !asset[key].as_f64().is_some_and(|n| n > 0.0) {
            return Err(CompileError::Invalid(format!(
                "Expected a positive image dimension at {path}.{key}."
            )));
        }
    }
    Ok(())
}

struct Context<'a> {
    target: Target,
    image_ids: HashSet<&'a str>,
    slots: &'a Value,
}

impl Context<'_> {
    fn composition(&self, raw: &Value, path: &str) -> CompileResult<()> {
        let layers = list(raw, path)?;
        for (index, layer) in layers.iter().enumerate() {
            let location = format!("{path}[{index}]");
            self.layer(layer, &location)?;
            masking::matte(layers, index, &location)?;
            masking::masks(layer, &location)?;
            support::validate_tree(layer, &location, self.slots)?;
            if !layer["ks"].is_null() {
                Transform::Layer.validate(&layer["ks"], &format!("{location}.ks"))?;
            }
        }
        Ok(())
    }

    fn layer(&self, layer: &Value, location: &str) -> CompileResult<()> {
        let ty = layer["ty"]
            .as_i64()
            .ok_or_else(|| format!("Expected an integer layer type at {location}.ty."))?;
        match ty {
            0 | 3 => (),
            2 if self.target == Target::Web => {
                if !layer["refId"]
                    .as_str()
                    .is_some_and(|id| self.image_ids.contains(id))
                {
                    return Err(CompileError::Invalid(format!(
                        "Expected an embedded WebP image at {location}.refId."
                    )));
                }
            }
            4 => {
                let field = format!("{location}.shapes");
                support::shapes(list(&layer["shapes"], &field)?, &field)?;
            }
            5 => text::validate(&layer["t"], &format!("{location}.t"))?,
            _ => {
                return Err(CompileError::Unsupported(format!(
                    "layer type {ty} at {location}.ty."
                )))
            }
        }
        if !layer["tm"].is_null() {
            if ty != 0 || self.target != Target::Web || layer["tm"]["a"] != 1 {
                return Err(CompileError::Unsupported(format!(
                    "time remapping at {location}.tm."
                )));
            }
            numeric(&layer["tm"], &format!("{location}.tm"), Scalar)?;
        }
        if layer["sr"].as_f64() == Some(0.0) {
            return Err(CompileError::Invalid(format!(
                "Expected nonzero layer stretch at {location}.sr."
            )));
        }
        for key in ["mb", "ct"] {
            if !inactive(&layer[key]) {
                return Err(CompileError::Unsupported(format!(
                    "layer property at {location}.{key}."
                )));
            }
        }
        if !empty(&layer["sy"]) {
            return Err(CompileError::Unsupported(format!(
                "layer styles at {location}.sy."
            )));
        }
        Ok(())
    }
}

fn list<'a>(value: &'a Value, path: &str) -> CompileResult<&'a [Value]> {
    match value {
        Value::Null => Ok(&[]),
        Value::Array(items) => Ok(items),
        _ => Err(CompileError::Invalid(format!(
            "Expected an array at {path}."
        ))),
    }
}

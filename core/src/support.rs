//! Shared feature checks. Shape-local properties are validated before
//! resolving interactions between inherited paints and group transforms.

mod animation;
mod groups;
mod paint;
mod path;
pub(crate) mod properties;
mod transform;

use crate::{CompileError, CompileResult};
pub(crate) use animation::validate_tree;
pub(crate) use path::geometry;
use properties::{
    fixed, mode, numeric, optional, position, scalar, scaled,
    Numeric::{Point, Scalar},
};
use serde_json::Value;
pub(crate) use transform::Transform;

pub(crate) fn shapes(items: &[Value], location: &str) -> CompileResult<()> {
    check_items(items, location)?;
    groups::validate(items, location)
}

fn check_items(items: &[Value], location: &str) -> CompileResult<()> {
    let mut transformed = false;
    let mut trim = None;
    let nested = items.iter().any(|s| s["ty"] == "gr");
    let mut morph = false;
    for (index, item) in items.iter().enumerate() {
        let path = format!("{location}[{index}]");
        let ty = item["ty"]
            .as_str()
            .ok_or_else(|| format!("Expected a shape type at {path}.ty."))?;
        match ty {
            "gr" => {
                let path = format!("{path}.it");
                check_items(groups::children(item, &path)?, &path)?;
            }
            "tr" => {
                if transformed {
                    return Err(CompileError::Unsupported(format!(
                        "multiple group transforms at {path}."
                    )));
                }
                Transform::Group.validate(item, &path)?;
                transformed = true;
            }
            "sh" => {
                mode(item, "d", &[1, 3], &path)?;
                morph |= path::validate(&item["ks"], &format!("{path}.ks"))?;
            }
            "rc" | "el" => {
                mode(item, "d", &[1, 3], &path)?;
                if ty == "rc" {
                    fixed(&item["r"], &format!("{path}.r"))?;
                    optional(item, "r", &path, Scalar)?;
                } else {
                    fixed(&item["p"], &format!("{path}.p"))?;
                }
                if let Some(center) = item.get("p") {
                    position(center, &format!("{path}.p"))?;
                }
                optional(item, "s", &path, Point)?;
            }
            "st" => paint::stroke(item, &path)?,
            "fl" | "gf" => {
                if nested && ty == "gf" {
                    return Err(CompileError::Unsupported(format!(
                        "{path} mixes a gradient fill with nested groups."
                    )));
                }
                paint::fill(item, &path)?;
            }
            "tm" => {
                if trim.is_some() {
                    return Err(CompileError::Unsupported(format!(
                        "{path} adds more than one trim-path modifier."
                    )));
                }
                if nested {
                    return Err(CompileError::Unsupported(format!(
                        "trim paths spanning nested groups at {path}."
                    )));
                }
                mode(item, "m", &[1, 2], &path)?;
                for key in ["s", "e", "o"] {
                    numeric(&item[key], &format!("{path}.{key}"), Scalar)?;
                }
                trim = Some(path);
            }
            "rp" => repeater(items, index, &path)?,
            _ => {
                return Err(CompileError::Unsupported(format!(
                    "{path}.ty specifies shape type \"{ty}\"."
                )))
            }
        }
    }
    let Some(trim) = trim else { return Ok(()) };
    if morph {
        return Err(CompileError::Unsupported(format!(
            "{trim} combines animated path geometry with a trim path."
        )));
    }
    if let Some(index) = items.iter().position(|s| s["d"] == 3) {
        return Err(CompileError::Unsupported(format!(
            "{location}[{index}].d combines a trim path with reversed shape direction."
        )));
    }
    Ok(())
}

fn repeater(items: &[Value], index: usize, path: &str) -> CompileResult<()> {
    if index != 2
        || items[0]["ty"] != "rc"
        || !matches!(items[1]["ty"].as_str(), Some("gf" | "fl"))
        || !(items.len() == 3 || (items.len() == 4 && items[3]["ty"] == "tr"))
    {
        return Err(CompileError::Unsupported(format!(
            "{path} needs a repeater after one rectangle and its fill."
        )));
    }
    let item = &items[index];
    mode(item, "m", &[1], path)?;
    for key in ["c", "o"] {
        fixed(&item[key], &format!("{path}.{key}"))?;
        optional(item, key, path, Scalar)?;
    }
    let count = scalar(&item["c"], 1.0);
    if count.fract() != 0.0 || !(1.0..=64.0).contains(&count) {
        return Err(CompileError::Unsupported(format!(
            "{path}.c requires 1–64 fixed copies."
        )));
    }
    let tr = &item["tr"];
    Transform::Repeater.validate(tr, &format!("{path}.tr"))?;
    for (field, changed) in [
        ("o", scalar(&item["o"], 0.0) != 0.0),
        ("tr.r", scalar(&tr["r"], 0.0) != 0.0),
        ("tr.s", scaled(tr)),
    ] {
        if changed {
            return Err(CompileError::Unsupported(format!(
                "{path}.{field} changes a translation-only repeater."
            )));
        }
    }
    Ok(())
}

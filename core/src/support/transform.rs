//! Layers, groups and translated rectangle copies share a 2D transform model.
//! Group opacity and repeater transforms must be static.

use super::properties::{fixed, numeric, position, scalar, Numeric::*};
use crate::{CompileError, CompileResult};
use serde_json::Value;

#[derive(Clone, Copy, Eq, PartialEq)]
pub(crate) enum Transform {
    Layer,
    Group,
    Repeater,
}

impl Transform {
    pub(crate) fn validate(self, item: &Value, path: &str) -> CompileResult<()> {
        let fields = item
            .as_object()
            .ok_or_else(|| format!("Expected a transform at {path}."))?;
        for (key, value) in fields {
            let location = format!("{path}.{key}");
            let name = key.as_str();
            if self == Self::Repeater
                || matches!(name, "a" | "sk" | "sa")
                || (self == Self::Group && name == "o")
            {
                fixed(value, &location)?;
            }
            match name {
                "a" => numeric(value, &location, Point)?,
                "p" => position(value, &location)?,
                "s" => numeric(value, &location, Scale)?,
                "r" => numeric(value, &location, Scalar)?,
                "o" if self != Self::Repeater => numeric(value, &location, Scalar)?,
                "so" | "eo" if self == Self::Repeater => numeric(value, &location, Scalar)?,
                "sk" | "sa" => {
                    numeric(value, &location, Scalar)?;
                    if scalar(value, 0.0) != 0.0 {
                        return Err(CompileError::Unsupported(format!("skew at {location}.")));
                    }
                }
                "nm" | "mn" | "ix" => (),
                "ty" | "hd" | "bm" | "cix" | "cl" | "ln" if self != Self::Layer => (),
                _ => {
                    return Err(CompileError::Unsupported(format!(
                        "transform property at {location}."
                    )))
                }
            }
        }
        Ok(())
    }
}

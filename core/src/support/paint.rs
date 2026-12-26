use super::properties::{
    animated, fixed, keyframes, mode, numeric, optional, scalar,
    Numeric::{Point, Scalar},
};
use crate::{CompileError, CompileResult};
use serde_json::Value;

pub(super) fn stroke(item: &Value, path: &str) -> CompileResult<()> {
    mode(item, "lc", &[1, 2, 3], path)?;
    mode(item, "lj", &[1, 2, 3], path)?;
    optional(item, "o", path, Scalar)?;
    optional(item, "w", path, Scalar)?;
    for key in ["t", "ml2"] {
        if item.get(key).is_some() {
            return Err(CompileError::Unsupported(format!(
                "variable-width strokes at {path}.{key}."
            )));
        }
    }
    if item.get("ml").is_some_and(|n| !n.is_number()) {
        return Err(CompileError::Invalid(format!(
            "Expected a numeric miter limit at {path}.ml."
        )));
    }
    if let Some(raw) = item.get("d") {
        dashes(raw, &format!("{path}.d"))?;
    }
    solid(item, path)
}

fn dashes(raw: &Value, path: &str) -> CompileResult<()> {
    let dashes = raw
        .as_array()
        .ok_or_else(|| format!("Expected a dash list at {path}."))?;
    let mut offset = false;
    let mut lengths = 0;
    let mut total = 0.0;
    for (index, dash) in dashes.iter().enumerate() {
        let location = format!("{path}[{index}]");
        numeric(&dash["v"], &format!("{location}.v"), Scalar)?;
        if dash["n"] == "o" {
            if offset {
                return Err(CompileError::Invalid(format!(
                    "Expected a single dash offset at {location}.n."
                )));
            }
            offset = true;
            continue;
        }
        let expected = if lengths % 2 == 0 { "d" } else { "g" };
        if dash["n"] != expected || animated(&dash["v"]) || scalar(&dash["v"], 0.0) <= 0.0 {
            return Err(CompileError::Unsupported(format!(
                "{location} must alternate positive fixed dash and gap lengths."
            )));
        }
        total += scalar(&dash["v"], 0.0);
        lengths += 1;
    }
    // A single dash is shorthand for equal dash and gap lengths.
    if lengths == 1 {
        total *= 2.0;
    }
    if (lengths != 1 && lengths % 2 != 0) || !total.is_finite() {
        return Err(CompileError::Unsupported(format!(
            "{path} must contain complete dash and gap pairs."
        )));
    }
    Ok(())
}

pub(super) fn fill(item: &Value, path: &str) -> CompileResult<()> {
    mode(item, "r", &[1, 2], path)?;
    fixed(&item["o"], &format!("{path}.o"))?;
    optional(item, "o", path, Scalar)?;
    if item["ty"] == "fl" {
        return solid(item, path);
    }

    match item["t"].as_u64() {
        Some(1) => {}
        Some(2) => {
            for key in ["h", "a"] {
                fixed(&item[key], &format!("{path}.{key}"))?;
                optional(item, key, path, Scalar)?;
            }
            if scalar(&item["h"], 0.0) != 0.0 {
                return Err(CompileError::Unsupported(format!(
                    "{path}.h uses an off-center radial gradient."
                )));
            }
        }
        _ => {
            return Err(CompileError::Unsupported(format!(
                "{path}.t specifies an unknown gradient type."
            )))
        }
    }
    let endpoint = |key: &str| {
        let prop = &item[key];
        fixed(prop, &format!("{path}.{key}"))?;
        numeric(prop, &format!("{path}.{key}"), Point)?;
        match (prop["k"][0].as_f64(), prop["k"][1].as_f64()) {
            (Some(x), Some(y)) => Ok((x, y)),
            _ => Err(CompileError::Invalid(format!(
                "Expected a point at {path}.{key}.k."
            ))),
        }
    };
    if endpoint("s")? == endpoint("e")? {
        return Err(CompileError::Unsupported(format!(
            "{path} has coincident gradient endpoints."
        )));
    }
    let count = item["g"]["p"].as_u64().filter(|n| *n >= 2).ok_or_else(|| {
        CompileError::Unsupported(format!(
            "{path}.g.p must specify at least two gradient colors."
        ))
    })?;
    palette(&item["g"]["k"], &format!("{path}.g.k"), Some(count))
}

fn solid(item: &Value, path: &str) -> CompileResult<()> {
    // A missing solid color is black in the Dart backend.
    if item["c"].is_null() {
        return Ok(());
    }
    palette(&item["c"], &format!("{path}.c"), None)
}

fn palette(property: &Value, path: &str, count: Option<u64>) -> CompileResult<()> {
    let mut layout = None;
    let mut check = |pose: &Value, location: &str| {
        let values = pose
            .as_array()
            .ok_or_else(|| format!("Expected a color array at {location}."))?;
        if let Some(index) = values
            .iter()
            .position(|v| !v.as_f64().is_some_and(|c| (0.0..=1.0).contains(&c)))
        {
            return Err(CompileError::Invalid(format!(
                "Expected color and stop values from 0 to 1 at {location}[{index}]."
            )));
        }
        let Some(count) = count else {
            if !matches!(values.len(), 3 | 4) {
                return Err(CompileError::Invalid(format!(
                    "Expected RGB or RGBA at {location}."
                )));
            }
            return Ok(());
        };

        let stops = gradient_stops(values, count, location)?;
        if layout.as_ref().is_some_and(|previous| previous != &stops) {
            return Err(CompileError::Unsupported(format!(
                "{location} animates gradient stop positions."
            )));
        }
        layout = Some(stops);
        Ok(())
    };

    if !animated(property) {
        return check(&property["k"], &format!("{path}.k"));
    }
    let keys = keyframes(&property["k"], path)?;
    for (i, key) in keys.iter().enumerate() {
        let location = format!("{path}.k[{i}]");
        let previous_end = i > 0 && i + 1 == keys.len() && !keys[i - 1]["e"].is_null();
        if !key["s"].is_null() || !previous_end {
            check(&key["s"], &format!("{location}.s"))?;
        }
        if let Some(end) = key.get("e") {
            check(end, &format!("{location}.e"))?;
        }
        shared_easing(key, &location)?;
    }
    Ok(())
}

fn shared_easing(key: &Value, location: &str) -> CompileResult<()> {
    for handle in ["i", "o"] {
        for axis in ["x", "y"] {
            let Some(values) = key[handle][axis].as_array() else {
                continue;
            };
            if values
                .windows(2)
                .any(|pair| pair[0].as_f64() != pair[1].as_f64())
            {
                return Err(CompileError::Unsupported(format!(
                    "{location}.{handle}.{axis} uses different easing for individual color channels."
                )));
            }
        }
    }
    Ok(())
}

fn gradient_stops(values: &[Value], count: u64, path: &str) -> CompileResult<Vec<f64>> {
    // RGB stops contain four values each. The optional opacity stops use
    // independent positions and have two values each.
    if count > (values.len() / 4) as u64 || !values.len().is_multiple_of(2) {
        return Err(CompileError::Invalid(format!(
            "Invalid gradient stop data at {path}."
        )));
    }
    let (rgb, alpha) = values.split_at(4 * count as usize);
    let mut stops = Vec::with_capacity(rgb.len() / 4 + alpha.len() / 2);
    for (data, stride) in [(rgb, 4), (alpha, 2)] {
        let mut previous = -1.0;
        for stop in data.iter().step_by(stride).filter_map(Value::as_f64) {
            if stop <= previous {
                return Err(CompileError::Unsupported(format!(
                    "{path} requires strictly increasing gradient stops."
                )));
            }
            stops.push(stop);
            previous = stop;
        }
    }
    Ok(stops)
}

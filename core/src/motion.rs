use crate::Object;
use serde_json::Value;

pub(super) fn prepare(layer: &mut Object, path: &str) -> Result<(), String> {
    if let Some(transform) = layer.get_mut("ks").and_then(Value::as_object_mut) {
        position(transform, &format!("{path}.ks"))?;
    }
    if let Some(shapes) = layer.get_mut("shapes").and_then(Value::as_array_mut) {
        prepare_shapes(shapes, &format!("{path}.shapes"))?;
    }
    Ok(())
}

fn prepare_shapes(shapes: &mut [Value], path: &str) -> Result<(), String> {
    for (index, shape) in shapes.iter_mut().enumerate() {
        match shape["ty"].as_str() {
            Some("gr") => {
                if let Some(items) = shape.get_mut("it").and_then(Value::as_array_mut) {
                    prepare_shapes(items, &format!("{path}[{index}].it"))?;
                }
            }
            Some("tr" | "rc") => {
                if let Some(transform) = shape.as_object_mut() {
                    position(transform, &format!("{path}[{index}]"))?;
                }
            }
            _ => {}
        }
    }
    Ok(())
}

fn position(transform: &mut Object, path: &str) -> Result<(), String> {
    let Some(frames) = transform
        .get_mut("p")
        .and_then(|p| p.get_mut("k"))
        .and_then(Value::as_array_mut)
    else {
        return Ok(());
    };
    for index in 0..frames.len().saturating_sub(1) {
        let (current, rest) = frames.split_at_mut(index + 1);
        let frame = &mut current[index];
        if frame["h"].as_f64() == Some(1.0) || (frame["to"].is_null() && frame["ti"].is_null()) {
            continue;
        }
        let location = format!("{path}.p.k[{index}]");
        let point =
            |value: &Value, frame: usize, key: &str| match (value[0].as_f64(), value[1].as_f64()) {
                (Some(x), Some(y)) => Ok([x, y]),
                _ => Err(format!(
                    "Expected two finite coordinates at {path}.p.k[{frame}].{key}."
                )),
            };
        let start = point(&frame["s"], index, "s")?;
        let outgoing = point(&frame["to"], index, "to")?;
        let end = if frame["e"].is_null() {
            point(&rest[0]["s"], index + 1, "s")?
        } else {
            point(&frame["e"], index, "e")?
        };
        let incoming = point(&frame["ti"], index, "ti")?;
        let samples = spatial_path(start, outgoing, incoming, end)
            .ok_or_else(|| format!("Spatial path exceeds the numeric range at {location}."))?;
        frame["llMotion"] = Value::from(Vec::from(samples));
    }
    Ok(())
}

type Point = [f64; 2];

/// Convert relative control points into equal-distance samples once, so both
/// axes use the same arc-length mapping during playback. Empty axes interpolate
/// linearly. The sampling density mirrors the established Flutter output.
fn spatial_path(
    start: Point,
    outgoing: Point,
    incoming: Point,
    end: Point,
) -> Option<[Vec<f64>; 2]> {
    const STEPS: usize = 150;
    let first = [start[0] + outgoing[0], start[1] + outgoing[1]];
    let last = [end[0] + incoming[0], end[1] + incoming[1]];
    if start == first && end == last {
        return Some(Default::default());
    }

    let mut points = [start; STEPS + 1];
    let mut distances = [0.0; STEPS + 1];
    for index in 1..=STEPS {
        let t = index as f64 / STEPS as f64;
        let u = 1.0 - t;
        points[index] = [0, 1].map(|axis| {
            start[axis] * (u * u * u)
                + first[axis] * (3.0 * u * u * t)
                + last[axis] * (3.0 * u * t * t)
                + end[axis] * (t * t * t)
        });
        let [dx, dy] = [0, 1].map(|axis| points[index][axis] - points[index - 1][axis]);
        distances[index] = distances[index - 1] + (dx * dx + dy * dy).sqrt();
    }
    let length = distances[STEPS];
    if !length.is_finite() {
        return None;
    }
    if length == 0.0 {
        return Some(Default::default());
    }

    let intervals = (length.ceil() as usize).clamp(2, STEPS);
    let mut samples = [0, 1].map(|axis| {
        if start[axis] == first[axis] && start[axis] == last[axis] && start[axis] == end[axis] {
            return Vec::new();
        }
        let mut values = Vec::with_capacity(intervals + 1);
        values.push(start[axis]);
        values
    });
    let mut segment = 1;
    for step in 1..intervals {
        let target = length * step as f64 / intervals as f64;
        while segment < STEPS && distances[segment] < target {
            segment += 1;
        }
        let fraction =
            (target - distances[segment - 1]) / (distances[segment] - distances[segment - 1]);
        for (axis, values) in samples.iter_mut().enumerate() {
            if !values.is_empty() {
                let from = points[segment - 1][axis];
                let to = points[segment][axis];
                values.push(from + (to - from) * fraction);
            }
        }
    }
    for (axis, values) in samples.iter_mut().enumerate() {
        if !values.is_empty() {
            values.push(end[axis]);
        }
    }
    Some(samples)
}

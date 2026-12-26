use crate::{required_positive, Object};
use serde_json::Value;
use std::collections::{HashMap, HashSet};

pub(super) struct Composition {
    index: usize,
    width: Option<f64>,
    height: Option<f64>,
}

pub(super) type Compositions = HashMap<String, Composition>;

/// Index all compositions before visiting any layer. Forward references and
/// repeated uses of a composition are valid, and image assets share the ID space.
pub(super) fn compositions(assets: &[Value]) -> Result<Compositions, String> {
    let mut ids = HashSet::new();
    let mut result = Compositions::new();
    for (index, asset) in assets.iter().enumerate() {
        let asset = asset
            .as_object()
            .ok_or_else(|| format!("Expected an object at $.assets[{index}]."))?;
        let id = asset
            .get("id")
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .ok_or_else(|| format!("Expected a non-empty string at $.assets[{index}].id."))?;
        if !ids.insert(id) {
            return Err(format!(
                "Expected unique asset ids; found duplicate id \"{id}\" at $.assets[{index}].id."
            ));
        }
        if asset.contains_key("layers") {
            let path = format!("$.assets[\"{id}\"]");
            result.insert(
                id.to_owned(),
                Composition {
                    index,
                    width: dimension(asset, "w", &path)?,
                    height: dimension(asset, "h", &path)?,
                },
            );
        }
    }
    Ok(result)
}

fn dimension(object: &Object, key: &str, path: &str) -> Result<Option<f64>, String> {
    if !object.contains_key(key) {
        return Ok(None);
    }
    required_positive(object, key)
        .map(Some)
        .map_err(|_| format!("Expected {path}.{key} to be a positive number."))
}

pub(super) fn resolve(layer: &Object, path: &str, assets: &Compositions) -> Result<usize, String> {
    let (id, target) = layer
        .get("refId")
        .and_then(Value::as_str)
        .and_then(|id| assets.get_key_value(id))
        .ok_or_else(|| {
            format!("Expected {path}.refId to reference a Lottie precomposition asset.")
        })?;
    let width = dimension(layer, "w", path)?.or(target.width);
    let height = dimension(layer, "h", path)?.or(target.height);
    if width.is_none() || height.is_none() {
        return Err(format!(
            "Expected positive w and h on the layer referencing asset \"{id}\" or on that asset."
        ));
    }
    Ok(target.index)
}

/// A JSON asset table is flat even when its reference chain is very deep.
/// Use an explicit stack so untrusted chains cannot exhaust the build host stack.
pub(super) fn validate_references(edges: &[Vec<usize>], assets: &Value) -> Result<(), String> {
    #[derive(Clone, Copy)]
    enum Visit {
        New,
        Active,
        Finished,
    }
    let mut visits = vec![Visit::New; edges.len()];
    let mut stack = vec![];
    for root in 0..edges.len() {
        if !matches!(visits[root], Visit::New) {
            continue;
        }
        visits[root] = Visit::Active;
        stack.push((root, edges[root].iter()));
        while let Some((index, children)) = stack.last_mut() {
            let Some(&child) = children.next() else {
                visits[*index] = Visit::Finished;
                stack.pop();
                continue;
            };
            match visits[child] {
                Visit::Finished => {}
                Visit::New => {
                    visits[child] = Visit::Active;
                    stack.push((child, edges[child].iter()));
                }
                Visit::Active => {
                    return Err(format!(
                        "Expected an acyclic precomposition graph; found a cycle at asset {}.",
                        assets[child]["id"]
                    ))
                }
            }
        }
    }
    Ok(())
}

#[derive(Default)]
pub(super) struct Parents {
    by_index: HashMap<i64, Option<i64>>,
    duplicates: HashSet<i64>,
    references: Vec<(i64, String)>,
}

impl Parents {
    pub(super) fn register(&mut self, layer: &Object, path: &str) -> Result<(), String> {
        let parent = integer(layer, "parent", path)?;
        if let Some(index) = integer(layer, "ind", path)? {
            if self.by_index.insert(index, parent).is_some() {
                self.duplicates.insert(index);
            }
        }
        if let Some(index) = parent {
            let name = layer.get("nm").and_then(Value::as_str).unwrap_or_default();
            self.references.push((index, name.to_owned()));
        }
        Ok(())
    }

    pub(super) fn validate(&self, path: &str) -> Result<(), String> {
        // Every layer has at most one parent. Crossing a completed chain is
        // safe, whereas returning to this chain means we found a cycle.
        let mut visited = HashMap::new();
        for (chain, (parent, name)) in self.references.iter().enumerate() {
            let mut next = Some(*parent);
            while let Some(index) = next {
                if let Some(&previous) = visited.get(&index) {
                    if previous == chain {
                        return Err(format!(
                            "Expected an acyclic layer parent hierarchy at {path}."
                        ));
                    }
                    break;
                }
                visited.insert(index, chain);
                if self.duplicates.contains(&index) {
                    return Err(format!(
                        "Expected unique layer indexes at {path}; found duplicate ind {index}."
                    ));
                }
                next = *self.by_index.get(&index).ok_or_else(|| format!(
                    "Expected parent {index} for layer \"{name}\" to reference a parsed layer at {path}."
                ))?;
            }
        }
        Ok(())
    }
}

fn integer(layer: &Object, key: &str, path: &str) -> Result<Option<i64>, String> {
    let Some(value) = layer.get(key).filter(|v| !v.is_null()) else {
        return Ok(None);
    };
    if let Some(index) = value.as_i64() {
        return Ok(Some(index));
    }
    match value.as_f64() {
        Some(n) if n.fract() == 0.0 && n >= i64::MIN as f64 && n < i64::MAX as f64 => {
            Ok(Some(n as i64))
        }
        _ => Err(format!("Expected an integer at {path}.{key}.")),
    }
}

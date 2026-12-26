//! Some shapes can be flattened into independent draws. Others need the
//! original hierarchy for shared paint, stroke scaling or opacity. Detect
//! incompatible combinations before either generator emits partial artwork.

use super::properties::{animated, changing, scalar, scaled};
use crate::{CompileError, CompileResult};
use serde_json::Value;

#[derive(Default)]
struct Layer {
    // Each visible paint belongs to one authored item. Inheriting it twice
    // or losing it to a child paint changes the result of flattening.
    uses: Vec<usize>,
    painted_motion: bool,
    scaled_stroke: bool,
    trim: bool,
    partial_opacity: bool,
    repeated: bool,
    primitive: Option<&'static str>,
}

#[derive(Copy, Clone, Default)]
struct Paints {
    fill: Option<usize>,
    stroke: Option<usize>,
}

#[derive(Default)]
struct Group {
    animated: bool,
    scaled: bool,
    draws: usize,
}

pub(super) fn children<'a>(item: &'a Value, path: &str) -> CompileResult<&'a [Value]> {
    item["it"]
        .as_array()
        .map(Vec::as_slice)
        .ok_or_else(|| CompileError::Invalid(format!("Expected an array at {path}.")))
}

pub(super) fn validate(items: &[Value], path: &str) -> CompileResult<()> {
    let mut layer = Layer::default();
    layer.group(items, path, Paints::default())?;

    let shared = layer.uses.iter().any(|&count| count != 1);
    if shared && layer.painted_motion && !rotating_cutout(items) {
        return Err(CompileError::Unsupported(format!(
            "{path} has an animated nested-group paint stack that cannot be preserved exactly."
        )));
    }
    if !shared && !layer.scaled_stroke {
        return Ok(());
    }
    let reason = if layer.trim {
        "trim paths with a nested paint stack"
    } else if layer.partial_opacity {
        "partial group opacity requiring atomic compositing"
    } else if layer.repeated {
        "each repeated rectangle must own its fill"
    } else if let Some(name) = layer.primitive {
        name
    } else {
        return Ok(());
    };
    Err(CompileError::Unsupported(format!("{reason} at {path}.")))
}

impl Layer {
    fn paint(&mut self, visible: bool) -> Option<usize> {
        if !visible {
            return None;
        }
        self.uses.push(0);
        Some(self.uses.len() - 1)
    }

    fn group(&mut self, items: &[Value], path: &str, inherited: Paints) -> CompileResult<Group> {
        let nested = items.iter().any(|item| item["ty"] == "gr");
        let trim = items.iter().any(|item| item["ty"] == "tm");
        let repeated = items.iter().any(|item| item["ty"] == "rp");
        self.trim |= trim;
        self.repeated |= repeated;
        if repeated && inherited.stroke.is_some() {
            return Err(CompileError::Unsupported(format!(
                "{path} requires each repeated rectangle to own its fill."
            )));
        }

        let (paints, local_strokes) = self.paints(items, inherited, nested);
        let mut group = self.child_groups(items, path, paints)?;
        let mut partial = false;
        if let Some(item) = items.iter().find(|s| s["ty"] == "tr") {
            group.animated |= ["r", "p", "s"].iter().any(|key| changing(&item[key]));
            group.scaled |= scaled(item);
            partial = !matches!(scalar(&item["o"], 100.0), 0.0 | 100.0);
        }

        for batch in items.split(|item| item["ty"] == "gr") {
            let geometry: Vec<_> = batch
                .iter()
                .filter(|item| matches!(item["ty"].as_str(), Some("sh" | "rc" | "el")))
                .collect();
            if nested && geometry.is_empty() {
                continue;
            }
            if let Some(id) = paints.fill {
                self.uses[id] += 1;
            }
            let strokes = local_strokes.unwrap_or_else(|| {
                if let Some(id) = paints.stroke {
                    self.uses[id] += 1;
                    1
                } else {
                    0
                }
            });
            if geometry.is_empty() {
                continue;
            }
            if let Some(kind) = geometry.iter().find_map(|item| primitive(item)) {
                if trim
                    || (geometry.len() > 1
                        && !geometry.iter().all(|s| s["ty"] == "rc" && s["d"] != 3))
                {
                    return Err(CompileError::Unsupported(format!(
                        "{path} uses {kind} with compound geometry or a trim path."
                    )));
                }
                self.primitive = Some(kind);
            }
            let compound = paints.fill.is_none() && geometry.iter().all(|s| s["ty"] == "sh");
            let paths = if trim || compound { 1 } else { geometry.len() };
            group.draws += usize::from(paints.fill.is_some()) + strokes * paths;
        }
        if partial && group.draws > 1 {
            return Err(CompileError::Unsupported(format!(
                "{path} uses partial group opacity across multiple draws."
            )));
        }
        self.partial_opacity |= partial;
        Ok(group)
    }

    fn paints(
        &mut self,
        items: &[Value],
        inherited: Paints,
        nested: bool,
    ) -> (Paints, Option<usize>) {
        // The last paint of each kind is inherited by every unpainted child.
        // Leaf groups keep the entire stroke stack.
        let mut paints = inherited;
        let mut local_strokes = None;
        for item in items {
            if item["ty"] == "fl" || item["ty"] == "gf" {
                paints.fill = self.paint(visible(item));
            } else if item["ty"] == "st" {
                paints.stroke = self.paint(visible(item));
                if !nested {
                    let count = local_strokes.get_or_insert(0);
                    if let Some(id) = paints.stroke {
                        self.uses[id] += 1;
                        *count += 1;
                    }
                }
            }
        }

        (paints, local_strokes)
    }

    // A parent paint applies to preceding siblings. Check it at the point
    // where it appears, before counting any geometry that follows it.
    fn child_groups(
        &mut self,
        items: &[Value],
        path: &str,
        paints: Paints,
    ) -> CompileResult<Group> {
        let mut group = Group::default();
        let mut scaled_motion = false;
        for (index, item) in items.iter().enumerate() {
            if item["ty"] == "gr" {
                let path = format!("{path}[{index}].it");
                let child = self.group(children(item, &path)?, &path, paints)?;
                group.animated |= child.animated;
                group.scaled |= child.scaled;
                scaled_motion |= child.animated && child.scaled;
                group.draws += child.draws;
            } else if visible(item) {
                self.painted_motion |= group.animated;
                if item["ty"] == "st" {
                    self.scaled_stroke |= group.scaled;
                    if scaled_motion {
                        return Err(CompileError::Unsupported(format!(
                            "{path}[{index}] applies a parent stroke across animated, scaled nested geometry."
                        )));
                    }
                }
            }
        }
        Ok(group)
    }
}

fn primitive(shape: &Value) -> Option<&'static str> {
    match shape["ty"].as_str()? {
        "el" if changing(&shape["s"]) => Some("animated ellipse size"),
        "rc" if changing(&shape["s"]) => Some("animated rectangle size"),
        "rc" if changing(&shape["p"]) => Some("animated rectangle position"),
        _ => None,
    }
}

fn visible(paint: &Value) -> bool {
    match paint["ty"].as_str() {
        Some("fl" | "gf") => scalar(&paint["o"], 100.0) > 0.0,
        Some("st") => {
            let positive = |p: &Value, default| {
                if animated(p) {
                    changing(p) || p["k"][0]["s"][0].as_f64().is_some_and(|n| n > 0.0)
                } else {
                    scalar(p, default) > 0.0
                }
            };
            positive(&paint["o"], 100.0) && positive(&paint["w"], 0.0)
        }
        _ => false,
    }
}

// A single rotating child can share a final fill with fixed paths. Keep the
// silhouette and its cutout in one compound path.
fn rotating_cutout(items: &[Value]) -> bool {
    let Some((paint, geometry)) = items.split_last() else {
        return false;
    };
    if paint["ty"] != "fl" || geometry.len() < 2 {
        return false;
    }
    let mut child = None;
    for item in geometry {
        if item["ty"] == "gr" && child.is_none() {
            child = item["it"].as_array();
        } else if item["ty"] != "sh" || animated(&item["ks"]) {
            return false;
        }
    }
    let Some(items) = child else { return false };
    let mut rotation = false;
    for item in items {
        if item["ty"] == "tr" && !rotation {
            rotation = changing(&item["r"])
                && !changing(&item["s"])
                && !animated(&item["p"])
                && !changing(&item["p"])
                && scalar(&item["o"], 100.0) == 100.0;
            if !rotation {
                return false;
            }
        } else if item["ty"] != "sh" || animated(&item["ks"]) {
            return false;
        }
    }
    rotation && items.len() > 1
}

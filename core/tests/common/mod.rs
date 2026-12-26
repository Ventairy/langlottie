//! Check the same source against both generators. A malformed document and
//! a well-formed but unsupported feature require different caller responses.
use langlottie_core::{compile, compile_web, CompileError};
use serde_json::{json, Value};

pub fn animation(layers: Value) -> Value {
    json!({ "fr": 30, "w": 100, "h": 100, "op": 60, "layers": layers })
}

pub fn accepts(document: &Value) {
    let input = document.to_string();
    for compile in [compile, compile_web] {
        compile(&input).unwrap();
    }
}

fn errors(document: &Value, path: &str) -> [CompileError; 2] {
    let input = document.to_string();
    [compile, compile_web].map(|compile| {
        let error = compile(&input).unwrap_err();
        assert!(
            error.message().contains(path),
            "{error} should identify {path}"
        );
        error
    })
}

pub fn unsupported(document: &Value, path: &str) {
    for error in errors(document, path) {
        assert!(matches!(error, CompileError::Unsupported(_)), "{error}");
    }
}

pub fn invalid(document: &Value, path: &str) {
    for error in errors(document, path) {
        assert!(matches!(error, CompileError::Invalid(_)), "{error}");
    }
}

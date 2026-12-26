//! Distinguish an invalid file from a valid feature the target cannot draw.
//! Both hosts use this category to report failures independently of the wording.
use std::fmt;

/// Outcome of compiling a Lottie document.
pub type CompileResult<T> = Result<T, CompileError>;

/// A diagnostic from the shared front end.
#[derive(Debug, Eq, PartialEq)]
pub enum CompileError {
    /// A malformed document, property, or reference.
    Invalid(String),
    /// An authored feature that cannot be reproduced by this target.
    Unsupported(String),
}

impl CompileError {
    /// Human-readable diagnostic including the affected source field.
    pub fn message(&self) -> &str {
        match self {
            Self::Invalid(message) | Self::Unsupported(message) => message,
        }
    }
}

impl fmt::Display for CompileError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        if matches!(self, Self::Unsupported(_)) {
            f.write_str("Unsupported: ")?;
        }
        f.write_str(self.message())
    }
}

impl std::error::Error for CompileError {}

impl From<String> for CompileError {
    fn from(message: String) -> Self {
        Self::Invalid(message)
    }
}

impl From<&str> for CompileError {
    fn from(message: &str) -> Self {
        Self::Invalid(message.to_owned())
    }
}

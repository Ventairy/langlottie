//! One byte protocol for the native and WebAssembly build hosts. Each host copies
//! its input into an owned allocation and releases both buffers after decoding.
use crate::{normalize, CompileError, Target};
use std::{slice, str};

#[no_mangle]
pub extern "C" fn ll_alloc(len: u32) -> *mut u8 {
    Box::into_raw(vec![0u8; len as usize].into_boxed_slice()).cast()
}

/// # Safety
/// The host must supply a live buffer from this library and its exact length once.
#[no_mangle]
pub unsafe extern "C" fn ll_free(ptr: *mut u8, len: u32) {
    let bytes = std::ptr::slice_from_raw_parts_mut(ptr, len as usize);
    unsafe { drop(Box::from_raw(bytes)) };
}

/// Return the byte count (u32 little endian), status (0 success, 1 invalid, 2 unsupported) and UTF-8 text.
/// # Safety
/// The input must remain readable for `len` bytes throughout the call.
#[no_mangle]
pub unsafe extern "C" fn ll_compile(ptr: *const u8, len: u32) -> *mut u8 {
    let input = unsafe { slice::from_raw_parts(ptr, len as usize) };
    encode(input, Target::Dart)
}

/// Compile for the web with the same byte protocol as the native generator.
/// # Safety
/// The input must remain readable for `len` bytes throughout the call.
#[no_mangle]
pub unsafe extern "C" fn ll_compile_web(ptr: *const u8, len: u32) -> *mut u8 {
    let input = unsafe { slice::from_raw_parts(ptr, len as usize) };
    encode(input, Target::Web)
}

fn encode(input: &[u8], target: Target) -> *mut u8 {
    const HEADER: usize = 5;
    // Serialize straight into the host buffer. The normalized file is usually
    // close to its source size, except for computed motion samples.
    let result = str::from_utf8(input)
        .map_err(|_| CompileError::from("Expected UTF-8 Lottie JSON"))
        .and_then(|source| normalize(source, target))
        .and_then(|model| {
            let mut bytes = Vec::with_capacity(HEADER + input.len());
            bytes.resize(HEADER, 0);
            serde_json::to_writer(&mut bytes, &model)
                .map_err(|error| CompileError::Invalid(error.to_string()))?;
            Ok(bytes)
        });
    let mut output = match result {
        Ok(bytes) => bytes,
        Err(error) => {
            let (status, message) = match error {
                CompileError::Invalid(message) => (1, message),
                CompileError::Unsupported(message) => (2, message),
            };
            let mut bytes = Vec::with_capacity(HEADER + message.len());
            bytes.resize(HEADER, 0);
            bytes[4] = status;
            bytes.extend_from_slice(message.as_bytes());
            bytes
        }
    };
    let length = (output.len() - HEADER) as u32;
    output[..4].copy_from_slice(&length.to_le_bytes());
    Box::into_raw(output.into_boxed_slice()).cast()
}

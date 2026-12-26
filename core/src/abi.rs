//! One byte protocol for the native and WebAssembly build hosts. Each host copies
//! its input into an owned allocation and releases both buffers after decoding.
use crate::{CompileError, CompileResult};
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
    encode(input, crate::compile)
}

/// Compile for the web with the same byte protocol as the native generator.
/// # Safety
/// The input must remain readable for `len` bytes throughout the call.
#[no_mangle]
pub unsafe extern "C" fn ll_compile_web(ptr: *const u8, len: u32) -> *mut u8 {
    let input = unsafe { slice::from_raw_parts(ptr, len as usize) };
    encode(input, crate::compile_web)
}

fn encode(input: &[u8], compile: fn(&str) -> CompileResult<String>) -> *mut u8 {
    let result = str::from_utf8(input)
        .map_err(|_| CompileError::from("Expected UTF-8 Lottie JSON"))
        .and_then(compile);
    let (status, message) = match result {
        Ok(model) => (0, model),
        Err(CompileError::Invalid(message)) => (1, message),
        Err(CompileError::Unsupported(message)) => (2, message),
    };
    let mut output = Vec::with_capacity(5 + message.len());
    output.extend_from_slice(&(message.len() as u32).to_le_bytes());
    output.push(status);
    output.extend_from_slice(message.as_bytes());
    Box::into_raw(output.into_boxed_slice()).cast()
}

// Copyright (c) 2023 Open Community Project Association https://ocpa.ch
// This software is published under the AGPLv3 license.

//! # C-API for the threaded libqaul
//!
//! This is the C compatible FFI of libqaul.
//! It can be used to start libqaul in an own
//! thread and communicate thread safe with it.
//! All functions are thread safe and can be
//! called from any external thread.

use std::ffi::{CStr, CString};
use std::os::raw::c_char;
use std::sync::atomic::Ordering::SeqCst;
use std::sync::{Arc, Mutex};

/// C FFI requires a global state handle because `extern "C"` functions
/// cannot carry context parameters. This is the ONLY global in the
/// non-Android/non-JNI code path.
static C_STATE: Mutex<Option<Arc<crate::QaulState>>> = Mutex::new(None);

/// Store the `QaulState` arc for C FFI functions.
pub(super) fn set_c_state(state: Arc<crate::QaulState>) {
    *C_STATE.lock().unwrap() = Some(state);
}

/// Retrieve the `QaulState` arc. Panics if libqaul has not been started.
pub(super) fn get_c_state() -> Arc<crate::QaulState> {
    C_STATE
        .lock()
        .unwrap()
        .as_ref()
        .expect("libqaul not started — call start() first")
        .clone()
}

/// test function
#[no_mangle]
pub extern "C" fn hello() -> *mut c_char {
    CString::new("Hello qaul!").unwrap().into_raw()
}

/// start libqaul in an own thread
///
/// This function initializes and starts libqaul.
/// It needs to be called before any other function
/// of this API.
#[no_mangle]
pub extern "C" fn start(s: *const c_char) {
    let c_str = unsafe {
        assert!(!s.is_null());

        CStr::from_ptr(s)
    };

    let r_str = c_str.to_str().unwrap();
    println!("{}", r_str.to_string());
    let _instance = super::start_instance_in_thread(r_str.to_string(), None);
}

/// Tell libqaul whether the app is in the foreground (iOS only)
/// 
/// false: libqaul rebuilds LAN/Internet without QUIC (iOS suspension safety).
/// true: rebuilds with QUIC again.
#[no_mangle]
pub extern "C" fn qaul_set_foreground(foreground: bool) {
    if let Some(state) = C_STATE.lock().unwrap().as_ref() {
        state.connections.quic_enabled.store(foreground, SeqCst);
    }
}

/// start libqaul on desktop operating systems
///
/// This function supports the following systems:
/// linux, macOS, windows
///
/// libqaul will create and find the common paths
/// to the data storage location. Therefore no path has
/// to be provided.
#[no_mangle]
pub extern "C" fn start_desktop() {
    let _instance = super::start_desktop();
}

/// check if libqaul finished initializing
///
/// Returns 1 when it finished, otherwise 0.
///
/// 1: initialization finished
/// 0: libqaul not initialized
///
/// Don't send any messages to libqaul before it finished initializing.
#[no_mangle]
pub extern "C" fn initialized() -> i32 {
    let state = get_c_state();
    if state.initialized.load(std::sync::atomic::Ordering::SeqCst) {
        return 1;
    }
    0
}

/// Yields the total number of messages queued to be received.
#[no_mangle]
pub extern "C" fn receivequeue() -> i32 {
    let state = get_c_state();
    crate::rpc::Rpc::receive_from_libqaul_queue_length(&*state) as i32
}

/// send RPC messages to libqaul
///
/// returns 0 on success and negative numbers on failure
///
/// 0  : success
/// -1 : pointer is null
/// -2 : message is too big
#[no_mangle]
pub extern "C" fn send_rpc_to_libqaul(message: *const u8, message_length: u32) -> i32 {
    // message-pointer sanity check
    if message.is_null() {
        log::error!("message pointer is null");
        return -1;
    }

    // check for message length
    // set a maximum message size to 500'000 bytes
    if message_length > 500000 {
        log::error!("message size to big! size is {} bytes", message_length);
        return -2;
    }

    // copy input buffer to libqaul
    let message_length_usize: usize = message_length as usize;
    let rust_buffer_owned: Vec<u8>;
    unsafe {
        //std::ptr::copy_nonoverlapping(message, rust_buffer.as_mut_ptr(), message_length_usize);
        let rust_buffer = &std::slice::from_raw_parts(message, message_length_usize).to_vec();
        rust_buffer_owned = rust_buffer.iter().cloned().collect();
    }

    // send it further to libqaul
    let state = get_c_state();
    crate::rpc::Rpc::send_to_libqaul(&*state, rust_buffer_owned);

    // return success
    0
}

/// receive RPC messages from libqaul
///
/// You need to provide the pointer to a buffer and declare
/// the length of a buffer.
/// If a message was received, this function copies the message
/// into the buffer.
///
/// The function returns the length of the message.
/// The return value '0' means no message was received.
///
/// A negative value is an error.
/// -1 : an error occurred
/// -2 : buffer to small
/// -3 : buffer pointer is null
#[no_mangle]
pub extern "C" fn receive_rpc_from_libqaul(buffer: *mut libc::c_uchar, buffer_length: u32) -> i32 {
    // poll rpc channel
    let state = get_c_state();
    let received = crate::rpc::Rpc::receive_from_libqaul(&*state);

    match received {
        Ok(message) => {
            // check if no message
            if message.len() == 0 {
                return 0;
            }

            // buffer-pointer sanity check
            if buffer.is_null() {
                log::error!("provided buffer pointer is null");
                return -3;
            }

            // check buffer len
            let buffer_length_usize: usize = buffer_length as usize;
            if message.len() >= buffer_length_usize {
                log::error!(
                    "Buffer size to small! message size: {} < buffer size {}",
                    message.len(),
                    buffer_length
                );
                // return -2: buffer size to small
                return -2;
            }

            // copy message into provided buffer
            unsafe {
                std::ptr::copy_nonoverlapping(message.as_ptr(), buffer, message.len());
            }

            // return message length
            let len: i32 = message.len() as i32;
            return len;
        }
        Err(err) => {
            // log error message
            log::error!("{:?}", err);
            // return -1: an error occurred
            return -1;
        }
    }
}

/// Get the number of messages cued for receiving
#[no_mangle]
pub extern "C" fn receive_rpc_from_libqaul_queued_length() -> i32 {
    // check rpc queue len
    let state = get_c_state();
    crate::rpc::Rpc::receive_from_libqaul_queue_length(&*state) as i32
}

/// Get the number of messages ever sent to rpc.
/// The counter is increased with every message sent to libqaul.
/// This function is mainly for debugging.
#[no_mangle]
pub extern "C" fn send_rpc_to_libqaul_count() -> i32 {
    // get message count of messages sent to libqaul
    let state = get_c_state();
    crate::rpc::Rpc::send_rpc_count(&*state)
}

/// send SYS messages to libqaul
///
/// returns 0 on success and negative numbers on failure
///
/// 0  : success
/// -1 : pointer is null
/// -2 : message is too big
#[no_mangle]
pub extern "C" fn send_sys_to_libqaul(message: *const u8, message_length: u32) -> i32 {
    // message-pointer sanity check
    if message.is_null() {
        log::error!("message pointer is null");
        return -1;
    }

    // check for message length
    // set a maximum message size to 500'000 bytes
    if message_length > 500000 {
        log::error!("message size to big! size is {} bytes", message_length);
        return -2;
    }

    // copy input buffer to libqaul
    let message_length_usize: usize = message_length as usize;
    let rust_buffer_owned: Vec<u8>;
    unsafe {
        //std::ptr::copy_nonoverlapping(message, rust_buffer.as_mut_ptr(), message_length_usize);
        let rust_buffer = &std::slice::from_raw_parts(message, message_length_usize).to_vec();
        rust_buffer_owned = rust_buffer.iter().cloned().collect();
    }

    // send it further to libqaul
    let state = get_c_state();
    crate::rpc::sys::Sys::send_to_libqaul(&*state, rust_buffer_owned);

    // return success
    0
}

// SPDX-License-Identifier: GPL-3.0-or-later
//! The calls to UDisks2 that busctl cannot make: a file that is open goes along, a password stays out of the arguments.
// New: looked at devices.rs (busctl, which shows its arguments to everybody and hands over no file) and zbus (forty crates for six calls)

use crate::devices::U;
use std::ffi::{c_char, c_int, c_void, CStr, CString};
use std::os::fd::{AsRawFd, FromRawFd, OwnedFd};
use std::ptr::{null, null_mut};

#[repr(C)]
struct Fault {
    name: *const c_char,
    message: *const c_char,
    need_free: c_int,
}

#[link(name = "systemd")]
unsafe extern "C" {
    fn sd_bus_open_system(bus: *mut *mut c_void) -> c_int;
    fn sd_bus_flush_close_unref(bus: *mut c_void) -> *mut c_void;
    fn sd_bus_set_allow_interactive_authorization(bus: *mut c_void, yes: c_int) -> c_int;
    fn sd_bus_set_method_call_timeout(bus: *mut c_void, microseconds: u64) -> c_int;
    fn sd_bus_call_method(bus: *mut c_void, to: *const c_char, path: *const c_char, interface: *const c_char, member: *const c_char, fault: *mut Fault, reply: *mut *mut c_void, types: *const c_char, ...) -> c_int;
    fn sd_bus_message_read(message: *mut c_void, types: *const c_char, ...) -> c_int;
    fn sd_bus_message_unref(message: *mut c_void) -> *mut c_void;
    fn sd_bus_error_free(fault: *mut Fault);
}

pub struct Refused {
    pub name: String,
    pub text: String,
}

impl Refused {
    pub fn is(&self, end: &str) -> bool {
        self.name.strip_prefix(U).and_then(|n| n.strip_prefix(".Error.")).is_some_and(|n| n.starts_with(end))
    }
}

struct Reply(*mut c_void);

impl Reply {
    fn text(&self) -> String {
        let mut found: *const c_char = null();
        let got = unsafe { sd_bus_message_read(self.0, c"s".as_ptr(), &mut found as *mut *const c_char) };
        if got > 0 && !found.is_null() { unsafe { CStr::from_ptr(found) }.to_string_lossy().into_owned() } else { String::new() }
    }

    fn object(&self) -> String {
        let mut found: *const c_char = null();
        let got = unsafe { sd_bus_message_read(self.0, c"o".as_ptr(), &mut found as *mut *const c_char) };
        if got > 0 && !found.is_null() { unsafe { CStr::from_ptr(found) }.to_string_lossy().into_owned() } else { String::new() }
    }

    fn file(&self) -> Option<OwnedFd> {
        let mut fd: c_int = -1;
        let got = unsafe { sd_bus_message_read(self.0, c"h".as_ptr(), &mut fd as *mut c_int) };
        let own = if got > 0 { unsafe { libc::fcntl(fd, libc::F_DUPFD_CLOEXEC, 3) } } else { -1 };
        (own >= 0).then(|| unsafe { OwnedFd::from_raw_fd(own) })
    }
}

impl Drop for Reply {
    fn drop(&mut self) {
        unsafe { sd_bus_message_unref(self.0) };
    }
}

pub struct Bus(*mut c_void);

impl Drop for Bus {
    fn drop(&mut self) {
        unsafe { sd_bus_flush_close_unref(self.0) };
    }
}

fn c(text: &str) -> CString {
    CString::new(text.replace('\0', "")).expect("no zero in it")
}

macro_rules! call {
    ($bus:expr, $path:expr, $part:expr, $member:expr, $types:expr $(, $arg:expr)*) => {{
        let (to, path, part, member) = (c(U), c($path), c(&format!("{U}.{}", $part)), c($member));
        let mut fault = Fault { name: null(), message: null(), need_free: 0 };
        let mut reply: *mut c_void = null_mut();
        let done = unsafe { sd_bus_call_method($bus.0, to.as_ptr(), path.as_ptr(), part.as_ptr(), member.as_ptr(), &mut fault, &mut reply, $types.as_ptr() $(, $arg)*) };
        finish(done, &mut fault, reply)
    }};
}

fn finish(done: c_int, fault: &mut Fault, reply: *mut c_void) -> Result<Reply, Refused> {
    if done >= 0 {
        return Ok(Reply(reply));
    }
    let read = |p: *const c_char| if p.is_null() { String::new() } else { unsafe { CStr::from_ptr(p) }.to_string_lossy().into_owned() };
    let mut said = Refused { name: read(fault.name), text: read(fault.message) };
    unsafe { sd_bus_error_free(fault) };
    if said.text.is_empty() {
        said.text = std::io::Error::from_raw_os_error(-done).to_string();
    }
    Err(said)
}

impl Bus {
    pub fn open(seconds: u64) -> Result<Bus, Refused> {
        let mut bus: *mut c_void = null_mut();
        let done = unsafe { sd_bus_open_system(&mut bus) };
        if done < 0 {
            return Err(Refused { name: String::new(), text: std::io::Error::from_raw_os_error(-done).to_string() });
        }
        unsafe {
            sd_bus_set_allow_interactive_authorization(bus, 1);
            sd_bus_set_method_call_timeout(bus, seconds * 1_000_000);
        }
        Ok(Bus(bus))
    }

    pub fn open_to_read(&self, block: &str) -> Result<OwnedFd, Refused> {
        let reply = call!(self, block, "Block", "OpenDevice", c"sa{sv}", c"r".as_ptr(), 0 as c_int)?;
        reply.file().ok_or(Refused { name: String::new(), text: "no file came".into() })
    }

    pub fn loop_to_read(&self, file: &OwnedFd) -> Result<String, Refused> {
        let yes: c_int = 1;
        let reply = call!(self, "/org/freedesktop/UDisks2/Manager", "Manager", "LoopSetup", c"ha{sv}", file.as_raw_fd(), 2 as c_int, c"read-only".as_ptr(), c"b".as_ptr(), yes, c"no-part-scan".as_ptr(), c"b".as_ptr(), yes)?;
        Ok(reply.object())
    }

    pub fn unlock_to_read(&self, block: &str, password: &str) -> Result<String, Refused> {
        let word = c(password);
        let yes: c_int = 1;
        let reply = call!(self, block, "Encrypted", "Unlock", c"sa{sv}", word.as_ptr(), 1 as c_int, c"read-only".as_ptr(), c"b".as_ptr(), yes);
        let mut bytes = word.into_bytes();
        bytes.fill(0);
        std::hint::black_box(&bytes);
        Ok(reply?.object())
    }

    pub fn mount(&self, block: &str, options: &str) -> Result<String, Refused> {
        let options = c(options);
        let reply = call!(self, block, "Filesystem", "Mount", c"a{sv}", 1 as c_int, c"options".as_ptr(), c"s".as_ptr(), options.as_ptr())?;
        Ok(reply.text())
    }

    pub fn unmount(&self, block: &str, force: bool) -> Result<(), Refused> {
        call!(self, block, "Filesystem", "Unmount", c"a{sv}", 1 as c_int, c"force".as_ptr(), c"b".as_ptr(), force as c_int).map(drop)
    }

    pub fn lock(&self, block: &str) -> Result<(), Refused> {
        call!(self, block, "Encrypted", "Lock", c"a{sv}", 0 as c_int).map(drop)
    }

    pub fn end_loop(&self, block: &str) -> Result<(), Refused> {
        call!(self, block, "Loop", "Delete", c"a{sv}", 0 as c_int).map(drop)
    }
}

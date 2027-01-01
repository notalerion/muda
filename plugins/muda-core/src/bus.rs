// SPDX-License-Identifier: GPL-3.0-or-later
//! The bus without a program in between. For movein the calls to UDisks2 that busctl cannot make: a file that is open goes along,
//! a password stays out of the arguments. For phones any call and any signal, read as JSON.
// New: looked at devices.rs (busctl, which shows its arguments to everybody and hands over no file) and zbus (forty crates for ten calls)

use crate::devices::U;
use serde_json::{json, Map, Value};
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
    fn sd_bus_open_user(bus: *mut *mut c_void) -> c_int;
    fn sd_bus_get_fd(bus: *mut c_void) -> c_int;
    fn sd_bus_process(bus: *mut c_void, heard: *mut *mut c_void) -> c_int;
    fn sd_bus_call(bus: *mut c_void, question: *mut c_void, microseconds: u64, fault: *mut Fault, reply: *mut *mut c_void) -> c_int;
    fn sd_bus_flush_close_unref(bus: *mut c_void) -> *mut c_void;
    fn sd_bus_set_allow_interactive_authorization(bus: *mut c_void, yes: c_int) -> c_int;
    fn sd_bus_set_method_call_timeout(bus: *mut c_void, microseconds: u64) -> c_int;
    fn sd_bus_call_method(bus: *mut c_void, to: *const c_char, path: *const c_char, interface: *const c_char, member: *const c_char, fault: *mut Fault, reply: *mut *mut c_void, types: *const c_char, ...) -> c_int;
    fn sd_bus_message_new_method_call(bus: *mut c_void, question: *mut *mut c_void, to: *const c_char, path: *const c_char, interface: *const c_char, member: *const c_char) -> c_int;
    fn sd_bus_message_set_auto_start(message: *mut c_void, yes: c_int) -> c_int;
    fn sd_bus_message_append_basic(message: *mut c_void, kind: c_char, value: *const c_void) -> c_int;
    fn sd_bus_message_peek_type(message: *mut c_void, kind: *mut c_char, inside: *mut *const c_char) -> c_int;
    fn sd_bus_message_enter_container(message: *mut c_void, kind: c_char, inside: *const c_char) -> c_int;
    fn sd_bus_message_exit_container(message: *mut c_void) -> c_int;
    fn sd_bus_message_read_basic(message: *mut c_void, kind: c_char, value: *mut c_void) -> c_int;
    fn sd_bus_message_skip(message: *mut c_void, types: *const c_char) -> c_int;
    fn sd_bus_message_get_path(message: *mut c_void) -> *const c_char;
    fn sd_bus_message_get_member(message: *mut c_void) -> *const c_char;
    fn sd_bus_message_get_sender(message: *mut c_void) -> *const c_char;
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

pub struct Reply(*mut c_void);

pub enum Arg<'a> {
    Text(&'a str),
    Yes(bool),
}

fn words(p: *const c_char) -> String {
    if p.is_null() { String::new() } else { unsafe { CStr::from_ptr(p) }.to_string_lossy().into_owned() }
}

impl Reply {
    fn text(&self) -> String {
        let mut found: *const c_char = null();
        let got = unsafe { sd_bus_message_read(self.0, c"s".as_ptr(), &mut found as *mut *const c_char) };
        if got > 0 { words(found) } else { String::new() }
    }

    fn object(&self) -> String {
        let mut found: *const c_char = null();
        let got = unsafe { sd_bus_message_read(self.0, c"o".as_ptr(), &mut found as *mut *const c_char) };
        if got > 0 { words(found) } else { String::new() }
    }

    pub fn path(&self) -> String {
        words(unsafe { sd_bus_message_get_path(self.0) })
    }

    pub fn member(&self) -> String {
        words(unsafe { sd_bus_message_get_member(self.0) })
    }

    pub fn sender(&self) -> String {
        words(unsafe { sd_bus_message_get_sender(self.0) })
    }

    /// Each argument, as busctl --json=short writes it but without the types
    pub fn all(&self) -> Vec<Value> {
        std::iter::from_fn(|| self.next()).collect()
    }

    fn next(&self) -> Option<Value> {
        let (mut kind, mut inside): (c_char, *const c_char) = (0, null());
        if unsafe { sd_bus_message_peek_type(self.0, &mut kind, &mut inside) } <= 0 {
            return None;
        }
        if matches!(kind as u8, b'a' | b'v' | b'r' | b'e') {
            let is_map = kind as u8 == b'a' && words(inside).starts_with('{');
            if unsafe { sd_bus_message_enter_container(self.0, kind, inside) } <= 0 {
                return None;
            }
            let mut found = self.all();
            unsafe { sd_bus_message_exit_container(self.0) };
            return Some(match kind as u8 {
                b'v' => found.pop().unwrap_or_default(),
                b'a' if is_map => found.iter().map(|pair| (pair[0].as_str().map_or_else(|| pair[0].to_string(), str::to_owned), pair[1].clone())).collect::<Map<_, _>>().into(),
                _ => found.into(),
            });
        }
        if kind as u8 == b'h' {
            return (unsafe { sd_bus_message_skip(self.0, c"h".as_ptr()) } >= 0).then_some(Value::Null);
        }
        let mut raw = [0u8; 8];
        if unsafe { sd_bus_message_read_basic(self.0, kind, raw.as_mut_ptr().cast()) } <= 0 {
            return None;
        }
        let [a, b, c, d, ..] = raw;
        Some(match kind as u8 {
            b's' | b'o' | b'g' => words(usize::from_ne_bytes(raw) as *const c_char).into(),
            b'b' => (u32::from_ne_bytes([a, b, c, d]) != 0).into(),
            b'y' => a.into(),
            b'n' => i16::from_ne_bytes([a, b]).into(),
            b'q' => u16::from_ne_bytes([a, b]).into(),
            b'i' => i32::from_ne_bytes([a, b, c, d]).into(),
            b'u' => u32::from_ne_bytes([a, b, c, d]).into(),
            b'x' => i64::from_ne_bytes(raw).into(),
            b't' => u64::from_ne_bytes(raw).into(),
            _ => json!(f64::from_ne_bytes(raw)),
        })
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
    let mut said = Refused { name: words(fault.name), text: words(fault.message) };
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

    pub fn of_the_user() -> Option<Bus> {
        let mut bus: *mut c_void = null_mut();
        (unsafe { sd_bus_open_user(&mut bus) } >= 0).then_some(Bus(bus))
    }

    /// Any call; a service that does not run is not started for it
    pub fn ask(&self, to: &str, path: &str, interface: &str, member: &str, args: &[Arg]) -> Result<Vec<Value>, Refused> {
        let (to, path, interface, member) = (c(to), c(path), c(interface), c(member));
        let mut fault = Fault { name: null(), message: null(), need_free: 0 };
        let mut question: *mut c_void = null_mut();
        let made = unsafe { sd_bus_message_new_method_call(self.0, &mut question, to.as_ptr(), path.as_ptr(), interface.as_ptr(), member.as_ptr()) };
        let question = finish(made, &mut fault, question)?;
        unsafe { sd_bus_message_set_auto_start(question.0, 0) };
        for arg in args {
            let done = match arg {
                Arg::Text(text) => unsafe { sd_bus_message_append_basic(question.0, b's' as c_char, c(text).as_ptr().cast()) },
                Arg::Yes(yes) => unsafe { sd_bus_message_append_basic(question.0, b'b' as c_char, (&c_int::from(*yes) as *const c_int).cast()) },
            };
            if done < 0 {
                return finish(done, &mut fault, null_mut()).map(|_| vec![]);
            }
        }
        let mut reply: *mut c_void = null_mut();
        let done = unsafe { sd_bus_call(self.0, question.0, 4_000_000, &mut fault, &mut reply) };
        finish(done, &mut fault, reply).map(|reply| reply.all())
    }

    /// For poll, once heard() has nothing more
    pub fn fd(&self) -> c_int {
        unsafe { sd_bus_get_fd(self.0) }
    }

    /// What came by itself; an error when the bus is gone
    pub fn heard(&self) -> Result<Option<Reply>, ()> {
        loop {
            let mut heard: *mut c_void = null_mut();
            match unsafe { sd_bus_process(self.0, &mut heard) } {
                ..0 => return Err(()),
                0 => return Ok(None),
                _ if !heard.is_null() => return Ok(Some(Reply(heard))),
                _ => {}
            }
        }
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

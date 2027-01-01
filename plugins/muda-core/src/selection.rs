// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at wl-copy (offers one kind), wl-clipboard-rs (does not say when a copy was read) and tools/clipboard-files
//! The clipboard with every kind a copy has: read whole, offered whole, and told when somebody reads it.
//! https://wayland.app/protocols/ext-data-control-v1

use std::error::Error;
use std::io::{ErrorKind, Read, Write};
use std::os::fd::{AsFd, AsRawFd, BorrowedFd};
use std::sync::Arc;
use std::thread::JoinHandle;
use std::time::{Duration, Instant};
use wayland_client::backend::{ObjectId, WaylandError};
use wayland_client::globals::{registry_queue_init, GlobalListContents};
use wayland_client::protocol::{wl_registry::WlRegistry, wl_seat::WlSeat};
use wayland_client::{delegate_noop, event_created_child, Connection, Dispatch, EventQueue, Proxy, QueueHandle};
use wayland_protocols::ext::data_control::v1::client::{
    ext_data_control_device_v1::{self as device, ExtDataControlDeviceV1 as Device},
    ext_data_control_manager_v1::ExtDataControlManagerV1 as Manager,
    ext_data_control_offer_v1::{self as offer, ExtDataControlOfferV1 as Offer},
    ext_data_control_source_v1::{self as source, ExtDataControlSourceV1 as Source},
};

type Answer<T> = Result<T, Box<dyn Error + Send + Sync>>;

pub struct Kind {
    pub name: String,
    pub data: Arc<[u8]>,
}

const MOST_BYTES: usize = 16 * 1024 * 1024;
const TO_READ: Duration = Duration::from_secs(2);
const NO_SECOND_READ_FOR: Duration = Duration::from_millis(300);
const NOBODY_ASKS: Duration = Duration::from_secs(3);
const WORDS_BEST_FIRST: [&str; 5] = ["text/plain;charset=utf-8", "UTF8_STRING", "text/plain", "STRING", "TEXT"];

fn is_words(name: &str) -> bool {
    name.starts_with("text/plain") || WORDS_BEST_FIRST.contains(&name) || name == "COMPOUND_TEXT"
}

/// Inkscape crashes when it is asked for all its kinds: https://github.com/Linus789/wl-clip-persist#troubleshooting
fn is_never_asked(name: &str) -> bool {
    name == "image/x-inkscape-svg"
}

fn is_secret(name: &str) -> bool {
    name.to_lowercase().contains("passwordmanager")
}

pub fn passing_words(words: &[u8]) -> Vec<Kind> {
    let data: Arc<[u8]> = words.into();
    let mark = Kind { name: "x-kde-passwordManagerHint".into(), data: Arc::from(&b"secret"[..]) };
    WORDS_BEST_FIRST.iter().map(|name| Kind { name: (*name).into(), data: data.clone() }).chain([mark]).collect()
}

#[derive(Default)]
struct State {
    arriving: Vec<(Offer, Vec<String>)>,
    copied: Option<(Offer, Vec<String>)>,
    ours: Option<ObjectId>,
    asked: Option<Instant>,
    writers: Vec<JoinHandle<()>>,
}

pub struct Clipboard {
    connection: Connection,
    queue: EventQueue<State>,
    state: State,
    manager: Manager,
    device: Device,
}

fn readable(from: BorrowedFd, limit: Option<Duration>) -> bool {
    let mut one = libc::pollfd { fd: from.as_raw_fd(), events: libc::POLLIN, revents: 0 };
    let wait = limit.map_or(-1, |l| i32::try_from(l.as_millis()).unwrap_or(i32::MAX).saturating_add(1));
    unsafe { libc::poll(&mut one, 1, wait) > 0 }
}

impl Clipboard {
    pub fn open() -> Answer<Self> {
        let connection = Connection::connect_to_env()?;
        let (globals, mut queue) = registry_queue_init::<State>(&connection)?;
        let hand = queue.handle();
        let seat: WlSeat = globals.bind(&hand, 1..=1, ())?;
        let manager: Manager = globals.bind(&hand, 1..=1, ())?;
        let device = manager.get_data_device(&seat, &hand, ());
        let mut state = State::default();
        queue.roundtrip(&mut state)?;
        Ok(Self { connection, queue, state, manager, device })
    }

    fn kinds(&self) -> &[String] {
        self.state.copied.as_ref().map_or(&[], |(_, kinds)| kinds)
    }

    pub fn holds_secret(&self) -> bool {
        self.kinds().iter().any(|kind| is_secret(kind))
    }

    pub fn holds_only_words(&self) -> bool {
        !self.kinds().is_empty() && self.kinds().iter().all(|kind| is_words(kind))
    }

    /// Nothing for a picture and for a secret
    pub fn words(&self) -> Answer<Option<Vec<u8>>> {
        let best = WORDS_BEST_FIRST.into_iter().find(|name| self.kinds().iter().any(|kind| kind == name));
        match best {
            Some(name) if !self.holds_secret() => self.read(name, Instant::now() + TO_READ, MOST_BYTES).map(Some),
            _ => Ok(None),
        }
    }

    /// The whole copy, to offer it again. Nothing when it cannot be had whole
    pub fn everything(&self) -> Option<Vec<Kind>> {
        let kinds = self.kinds();
        if kinds.is_empty() || self.holds_secret() || kinds.iter().any(|kind| is_never_asked(kind)) {
            return None;
        }
        let until = Instant::now() + TO_READ;
        let mut left = MOST_BYTES;
        kinds
            .iter()
            .map(|name| {
                let data = self.read(name, until, left).ok()?;
                left -= data.len();
                Some(Kind { name: name.clone(), data: data.into() })
            })
            .collect()
    }

    fn read(&self, name: &str, until: Instant, most: usize) -> Answer<Vec<u8>> {
        let (offer, _) = self.state.copied.as_ref().ok_or("nothing is copied")?;
        let (mut from, to) = std::io::pipe()?;
        offer.receive(name.into(), to.as_fd());
        self.connection.flush()?;
        drop(to);
        let mut data = vec![];
        let mut part = [0; 65536];
        loop {
            if !readable(from.as_fd(), Some(until.saturating_duration_since(Instant::now()))) {
                return Err("the program that copied does not answer".into());
            }
            match from.read(&mut part)? {
                0 => return Ok(data),
                n if data.len() + n > most => return Err("too large".into()),
                n => data.extend_from_slice(&part[..n]),
            }
        }
    }

    pub fn offer(&mut self, kinds: Vec<Kind>) -> Answer<()> {
        let names: Vec<String> = kinds.iter().map(|kind| kind.name.clone()).collect();
        let source = self.manager.create_data_source(&self.queue.handle(), kinds);
        names.into_iter().for_each(|name| source.offer(name));
        self.device.set_selection(Some(&source));
        self.state.ours = Some(source.id());
        self.connection.flush()?;
        Ok(())
    }

    /// Nobody has copied anything since offer()
    pub fn is_ours(&self) -> bool {
        self.state.ours.is_some()
    }

    fn turn(&mut self, limit: Option<Duration>) -> Answer<()> {
        self.queue.flush()?;
        if self.queue.dispatch_pending(&mut self.state)? > 0 {
            return Ok(());
        }
        let Some(guard) = self.queue.prepare_read() else { return Ok(()) };
        if readable(guard.connection_fd(), limit) {
            match guard.read() {
                Err(WaylandError::Io(e)) if e.kind() == ErrorKind::WouldBlock => {}
                done => drop(done?),
            }
        }
        self.queue.dispatch_pending(&mut self.state)?;
        Ok(())
    }

    pub fn serve_for(&mut self, time: Duration) -> Answer<()> {
        let until = Instant::now() + time;
        while self.is_ours() && Instant::now() < until {
            self.turn(Some(until.saturating_duration_since(Instant::now())))?;
        }
        Ok(())
    }

    /// Until the window has read what was offered; `pressed` tells its requests from those of the watchers before it
    pub fn serve_until_read(&mut self, pressed: Instant) -> Answer<()> {
        while self.is_ours() {
            let until = self.state.asked.filter(|&at| at >= pressed).map_or(pressed + NOBODY_ASKS, |at| at + NO_SECOND_READ_FOR);
            let left = until.saturating_duration_since(Instant::now());
            if left.is_zero() {
                break;
            }
            self.turn(Some(left))?;
        }
        Ok(())
    }

    /// Until somebody else copies, or wl-clip-persist has taken it over
    pub fn serve(mut self) -> Answer<()> {
        while self.is_ours() {
            self.turn(None)?;
        }
        for writer in self.state.writers {
            let _ = writer.join();
        }
        Ok(())
    }
}

impl Dispatch<WlRegistry, GlobalListContents> for State {
    fn event(_: &mut Self, _: &WlRegistry, _: <WlRegistry as Proxy>::Event, _: &GlobalListContents, _: &Connection, _: &QueueHandle<Self>) {}
}

delegate_noop!(State: ignore WlSeat);
delegate_noop!(State: Manager);

impl Dispatch<Device, ()> for State {
    fn event(state: &mut Self, _: &Device, event: device::Event, _: &(), _: &Connection, _: &QueueHandle<Self>) {
        let mut take = |id: Option<Offer>| {
            let at = id.and_then(|id| state.arriving.iter().position(|(offer, _)| *offer == id));
            at.map(|at| state.arriving.swap_remove(at))
        };
        match event {
            device::Event::DataOffer { id } => state.arriving.push((id, vec![])),
            device::Event::Selection { id } => {
                let new = take(id);
                if let Some((old, _)) = std::mem::replace(&mut state.copied, new) {
                    old.destroy();
                }
            }
            device::Event::PrimarySelection { id } => {
                if let Some((marked, _)) = take(id) {
                    marked.destroy();
                }
            }
            _ => {}
        }
    }

    event_created_child!(State, Device, [device::EVT_DATA_OFFER_OPCODE => (Offer, ())]);
}

impl Dispatch<Offer, ()> for State {
    fn event(state: &mut Self, from: &Offer, event: offer::Event, _: &(), _: &Connection, _: &QueueHandle<Self>) {
        let offer::Event::Offer { mime_type } = event else { return };
        if let Some((_, kinds)) = state.arriving.iter_mut().find(|(offer, _)| offer == from) {
            if !kinds.contains(&mime_type) {
                kinds.push(mime_type);
            }
        }
    }
}

impl Dispatch<Source, Vec<Kind>> for State {
    fn event(state: &mut Self, from: &Source, event: source::Event, kinds: &Vec<Kind>, _: &Connection, _: &QueueHandle<Self>) {
        match event {
            source::Event::Send { mime_type, fd } => {
                state.asked = Some(Instant::now());
                let Some(data) = kinds.iter().find(|kind| kind.name == mime_type).map(|kind| kind.data.clone()) else { return };
                state.writers.retain(|writer| !writer.is_finished());
                state.writers.push(std::thread::spawn(move || {
                    let _reader_may_be_gone = std::fs::File::from(fd).write_all(&data);
                }));
            }
            source::Event::Cancelled => {
                if state.ours == Some(from.id()) {
                    state.ours = None;
                }
                from.destroy();
            }
            _ => {}
        }
    }
}

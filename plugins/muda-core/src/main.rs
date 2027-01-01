// SPDX-License-Identifier: GPL-3.0-or-later
//! The helpers of muda that run often, run always, or that somebody waits for. One program, a name for each:
//!
//!   muda-core app-icons ...      icons and window names of every program (icons.rs)
//!   muda-core bins ...           deleted files at home and on drives: count, size, empty (bins.rs)
//!   muda-core openers            programs that are new and open a known type (openers.rs)
//!   muda-core clipboard ...      history of the clipboard (clipboard.rs)
//!   muda-core desktop-files    what lies on the desktop (desk.rs)
//!   muda-core devices ...      drives that can be taken out, the device page (devices.rs)
//!   muda-core largest ...      the largest files and folders of a folder (largest.rs)
//!   muda-core long-picture ...   one picture of a part while somebody scrolls it (long_picture/)
//!   muda-core movein             the things of another computer or disk (movein/)
//!   muda-core phones             the phones of KDE Connect and what they send (phones.rs)
//!   muda-core recent [COUNT]     files opened last (recent.rs)
//!   muda-core sizes ...        what folders take on the disk (sizes.rs)
//!   muda-core task-monitor ...   numbers of the Task Manager (monitor/)
//!   muda-core watch              says it before memory or disk are full, and when a camera is opened or closed (watch.rs)

/// Std's own panic when who asked is gone and its pipe is closed, https://doc.rust-lang.org/std/macro.println.html#panics
macro_rules! println {
    ($($said:tt)*) => {{ let _ = std::io::Write::write_fmt(&mut std::io::stdout(), format_args!("{}\n", format_args!($($said)*))); }};
}
macro_rules! eprintln {
    ($($said:tt)*) => {{ let _ = std::io::Write::write_fmt(&mut std::io::stderr(), format_args!("{}\n", format_args!($($said)*))); }};
}

mod bins;
mod bus;
mod clipboard;
mod desk;
mod desktop;
mod devices;
mod icons;
mod largest;
mod long_picture;
mod monitor;
mod movein;
mod openers;
mod phones;
mod recent;
mod selection;
mod sizes;
mod util;
mod watch;

use std::process::ExitCode;

fn main() -> ExitCode {
    let args: Vec<String> = std::env::args_os().skip(1).map(|a| a.to_string_lossy().into_owned()).collect();
    let rest = args.get(1..).unwrap_or(&[]);
    match args.first().map(String::as_str) {
        Some("app-icons") => icons::main(rest),
        Some("bins") => bins::main(rest),
        Some("openers") => openers::main(),
        Some("clipboard") => clipboard::main(rest),
        Some("phones") => phones::main(),
        Some("recent") => recent::main(rest),
        Some("desktop-files") => desk::main(),
        Some("devices") => devices::main(rest),
        Some("movein") => movein::main(rest),
        Some("long-picture") => long_picture::main(rest),
        Some("largest") => largest::main(std::env::args_os().skip(2)),
        Some("sizes") => sizes::main(std::env::args_os().skip(2)),
        Some("task-monitor") => monitor::main(rest),
        Some("watch") => watch::main(),
        _ => {
            eprintln!("usage: muda-core app-icons | bins | openers | clipboard | recent | desktop-files | devices | largest | long-picture | movein | phones | sizes | task-monitor | watch ...");
            ExitCode::from(2)
        }
    }
}

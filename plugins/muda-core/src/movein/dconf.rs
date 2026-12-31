// SPDX-License-Identifier: GPL-3.0-or-later
//! One text out of the settings file of GNOME (`~/.config/dconf/user`), read as data. dconf itself would open the file to write.
// From: https://gitlab.gnome.org/GNOME/gvdb/-/blob/main/gvdb/gvdb-format.h (the layout, LGPL-2.1-or-later)
// New: looked at the crate gvdb (needs zvariant and flate2 for one text)

const NO_PARENT: u32 = u32::MAX;
const ITEM: usize = 24;

fn number(all: &[u8], at: usize) -> Option<u32> {
    Some(u32::from_le_bytes(all.get(at..at.checked_add(4)?)?.try_into().ok()?))
}

fn part(all: &[u8], at: usize) -> Option<&[u8]> {
    all.get(number(all, at)? as usize..number(all, at + 4)? as usize)
}

struct Item<'a> {
    parent: u32,
    name: &'a [u8],
    kind: u8,
    value: Option<&'a [u8]>,
}

fn item<'a>(all: &'a [u8], items: &[u8], index: usize) -> Option<Item<'a>> {
    let one = items.get(index * ITEM..(index + 1) * ITEM)?;
    let start = number(one, 8)? as usize;
    let long = u16::from_le_bytes([one[12], one[13]]) as usize;
    let value = all.get(number(one, 16)? as usize..number(one, 20)? as usize);
    Some(Item { parent: number(one, 4)?, name: all.get(start..start + long)?, kind: one[14], value })
}

fn full_name(all: &[u8], items: &[u8], last: &Item) -> Option<String> {
    let mut parts = vec![last.name];
    let mut parent = last.parent;
    while parent != NO_PARENT {
        if parts.len() > 32 {
            return None;
        }
        let above = item(all, items, parent as usize)?;
        parts.push(above.name);
        parent = above.parent;
    }
    parts.reverse();
    String::from_utf8(parts.concat()).ok()
}

pub fn text(all: &[u8], wanted: &str) -> Option<String> {
    if all.get(..8)? != b"GVariant" {
        return None;
    }
    let table = part(all, 16)?;
    let bloom = (number(table, 0)? & 0x07FF_FFFF) as usize;
    let buckets = number(table, 4)? as usize;
    let items = table.get(8 + (bloom + buckets) * 4..)?;
    let found = (0..items.len() / ITEM).filter_map(|i| item(all, items, i)).find(|i| i.kind == b'v' && full_name(all, items, i).as_deref() == Some(wanted))?;
    let text = found.value?.strip_suffix(b"\0\0s")?;
    String::from_utf8(text.into()).ok()
}

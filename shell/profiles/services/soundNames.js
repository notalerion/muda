// SPDX-License-Identifier: GPL-3.0-or-later
.pragma library

function inUse(sockets) {
    return sockets.filter(s => s.now);
}

function alike(sockets, socket, same) {
    return inUse(sockets).filter(s => s.kind === socket.kind && same(s));
}

function keyOf(sockets, socket) {
    if (socket.screen !== "" && alike(sockets, socket, s => s.screen === socket.screen).length < 2)
        return `screen|${socket.screen}`;
    return [socket.id, socket.port, socket.screen].filter(Boolean).join("|");
}

function automatic(sockets, socket, plain, described) {
    const word = plain(socket);
    const twins = alike(sockets, socket, s => s.id === socket.id || plain(s) === word);
    if (twins.length < 2)
        return word;
    if (twins.filter(s => s.chip === socket.chip).length < 2)
        return `${word} (${socket.chip})`;
    if (socket.product !== "")
        return described(socket.id) || word;
    return `${word} ${twins.findIndex(s => s.id === socket.id) + 1}`;
}

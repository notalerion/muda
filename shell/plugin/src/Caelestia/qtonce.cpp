// SPDX-License-Identifier: GPL-3.0-or-later
// Two things Qt does again and again for nothing, asked once instead.
//
// 1. The first picture of a window. For every window that shows, Qt Quick makes a whole OpenGL context on the thread of the interface and throws it
// away again, only to learn which picture format it would get (QRhiGles2InitParams::newFallbackSurface, "this may be
// heavy" says its source). A panel is a new window at every opening, and at the start it is one after the other.
// The answer is always the same, so it is asked once for each format and remembered.
//
// 2. The start of the desktop. The modules that are part of Quickshell's own program name a library that does not exist.
// Qt then looks for it beside the program (resolvePlugin in qqmlpluginimporter.cpp), and for a folder with more than 100
// files, such as /usr/bin, it makes the list of all files anew each time (fileExists in qqmltypeloader.cpp): 34 times
// 4000 names while the taskbar waits. No library of ours lies there, so it is told a folder that does not exist.
//
// Only with MUDA_FAST_QT=1: it reaches into Qt, so it stays off until the gain is seen on a real graphics card.
// Qt has no setting for either. Its libraries find both functions through their tables of addresses; ours are put in
// there. Where a name or a table is not found, as in a Qt that changed, nothing happens and all is as before.
#include <qlist.h>
#include <qoffscreensurface.h>
#include <qstring.h>
#include <qsurfaceformat.h>

#if defined(__linux__) && defined(__x86_64__) && defined(__GLIBC__)

#include <algorithm>
#include <elf.h>
#include <link.h>
#include <string_view>
#include <sys/mman.h>
#include <unistd.h>
#include <utility>

namespace {

using NewSurface = QOffscreenSurface* (*)(const QSurfaceFormat&);

NewSurface ofQt = nullptr;

QOffscreenSurface* newSurface(const QSurfaceFormat& wanted) {
    // Only ever called on the thread of the interface, as every QOffscreenSurface
    static QList<std::pair<QSurfaceFormat, QSurfaceFormat>> known;
    for (const auto& [asked, got] : std::as_const(known)) {
        if (asked == wanted) {
            auto* const surface = new QOffscreenSurface;
            surface->setFormat(got);
            surface->create();
            return surface;
        }
    }

    auto* const surface = ofQt(wanted);
    if (surface && surface->isValid())
        known.emplaceBack(wanted, surface->requestedFormat());
    return surface;
}

QString noFolder() {
    return QStringLiteral("/nonexistent");
}

struct Change {
    std::string_view library;
    std::string_view name;
    void* ours;
    void** theirs;
};

void put(const Change& change, const dl_phdr_info* info, const ElfW(Rela) * entries, size_t bytes, const ElfW(Sym) * symbols, const char* names) {
    for (size_t i = 0; i < bytes / sizeof(*entries); i++) {
        const auto type = ELF64_R_TYPE(entries[i].r_info);
        if ((type != R_X86_64_GLOB_DAT && type != R_X86_64_JUMP_SLOT) || change.name != names + symbols[ELF64_R_SYM(entries[i].r_info)].st_name)
            continue;

        auto** const slot = reinterpret_cast<void**>(info->dlpi_addr + entries[i].r_offset);
        const auto size = static_cast<ElfW(Addr)>(sysconf(_SC_PAGESIZE));
        auto* const page = reinterpret_cast<void*>(reinterpret_cast<ElfW(Addr)>(slot) & ~(size - 1));
        if (!*slot || mprotect(page, size, PROT_READ | PROT_WRITE) != 0)
            continue;
        if (change.theirs)
            *change.theirs = *slot;
        *slot = change.ours;

        // Read only again where the linker had made it so
        for (int h = 0; h < info->dlpi_phnum; h++) {
            const auto& part = info->dlpi_phdr[h];
            const auto at = reinterpret_cast<ElfW(Addr)>(slot) - info->dlpi_addr;
            if (part.p_type == PT_GNU_RELRO && at >= part.p_vaddr && at < part.p_vaddr + part.p_memsz)
                mprotect(page, size, PROT_READ);
        }
    }
}

int look(dl_phdr_info* info, size_t /*size*/, void* /*data*/) {
    // In here, because this runs before what stands outside is sure to be ready
    static const Change changes[] = {
        { "/libQt6Quick.so.", "_ZN19QRhiGles2InitParams18newFallbackSurfaceERK14QSurfaceFormat", reinterpret_cast<void*>(&newSurface),
            reinterpret_cast<void**>(&ofQt) },
        { "/libQt6Qml.so.", "_ZN16QCoreApplication18applicationDirPathEv", reinterpret_cast<void*>(&noFolder), nullptr },
    };

    const auto* const change = std::ranges::find_if(changes, [&](const Change& c) {
        return std::string_view(info->dlpi_name).find(c.library) != std::string_view::npos;
    });
    if (change == std::end(changes))
        return 0;

    const ElfW(Rela)* entries[2] = {};
    size_t bytes[2] = {};
    const ElfW(Sym)* symbols = nullptr;
    const char* names = nullptr;
    for (int h = 0; h < info->dlpi_phnum; h++) {
        if (info->dlpi_phdr[h].p_type != PT_DYNAMIC)
            continue;
        // glibc has made these addresses whole already
        for (const auto* d = reinterpret_cast<const ElfW(Dyn)*>(info->dlpi_addr + info->dlpi_phdr[h].p_vaddr); d->d_tag != DT_NULL; d++) {
            switch (d->d_tag) {
            case DT_RELA: entries[0] = reinterpret_cast<const ElfW(Rela)*>(d->d_un.d_ptr); break;
            case DT_RELASZ: bytes[0] = d->d_un.d_val; break;
            case DT_JMPREL: entries[1] = reinterpret_cast<const ElfW(Rela)*>(d->d_un.d_ptr); break;
            case DT_PLTRELSZ: bytes[1] = d->d_un.d_val; break;
            case DT_SYMTAB: symbols = reinterpret_cast<const ElfW(Sym)*>(d->d_un.d_ptr); break;
            case DT_STRTAB: names = reinterpret_cast<const char*>(d->d_un.d_ptr); break;
            default: break;
            }
        }
    }
    if (symbols && names) {
        for (int i = 0; i < 2; i++) {
            if (entries[i])
                put(*change, info, entries[i], bytes[i], symbols, names);
        }
    }
    return 0;
}

[[gnu::constructor]] void begin() {
    if (qEnvironmentVariableIsSet("MUDA_FAST_QT"))
        dl_iterate_phdr(look, nullptr);
}

} // namespace

#endif

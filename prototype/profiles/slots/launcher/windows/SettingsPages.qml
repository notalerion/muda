// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

// Pages of our Settings that the search of Start finds. `page` is the name in settings/pages/PageTable.qml.
// `words` are never shown: what people type, in English, Spanish and Portuguese, without accents.
QtObject {
    id: root

    required property var services

    readonly property var pages: [
        { page: "display", name: tr("Display"), words: "screen monitor resolution scale brightness pantalla brillo resolucion ecra tela brilho resolucao" },
        { page: "sound", name: tr("Sound"), words: "audio volume speaker microphone sonido volumen altavoz som coluna microfone" },
        { page: "volume-mixer", name: tr("Volume mixer"), words: "mezclador volumen misturador" },
        { page: "notifications", name: tr("Notifications"), words: "do not disturb notificaciones no molestar notificacoes nao incomodar" },
        { page: "power", name: tr("Power & battery"), words: "sleep energy energia bateria suspender" },
        { page: "storage", name: tr("Storage"), words: "disk space almacenamiento disco espacio armazenamento espaco" },
        { page: "bluetooth", name: tr("Bluetooth & devices"), words: "mouse headphones dispositivos raton auriculares rato auscultadores" },
        { page: "add-device", name: tr("Add a device"), words: "bluetooth pair emparejar anadir emparelhar adicionar" },
        { page: "network", name: tr("Network & internet"), words: "ethernet red internet rede" },
        { page: "wifi", name: tr("Wi-Fi"), words: "wifi wireless inalambrica sem fios" },
        { page: "vpn", name: tr("VPN"), words: "private network" },
        { page: "hotspot", name: tr("Mobile hotspot"), words: "share tethering compartir zona con cobertura inalambrica partilhar" },
        { page: "multitasking", name: tr("Multitasking"), words: "snap windows alt tab desktops multitarea acoplar ventanas escritorios multitarefa janelas" },
        { page: "clipboard", name: tr("Clipboard"), words: "copy paste history portapapeles copiar pegar historial area de transferencia colar" },
        { page: "personalization", name: tr("Personalization"), words: "style personalizacion estilo personalizacao" },
        { page: "background", name: tr("Background"), words: "wallpaper fondo fundo papel de parede" },
        { page: "colors", name: tr("Colors"), words: "dark light accent mode colores oscuro claro cores escuro" },
        { page: "themes", name: tr("Themes"), words: "style temas estilo" },
        { page: "lock-screen", name: tr("Lock screen"), words: "bloqueo bloqueio ecra" },
        { page: "taskbar", name: tr("Taskbar"), words: "barra de tareas tarefas" },
        { page: "fonts", name: tr("Fonts"), words: "letter fuentes letra tipos fontes" },
        { page: "installed-apps", name: tr("Installed apps"), words: "uninstall remove desinstalar aplicaciones aplicacoes" },
        { page: "default-apps", name: tr("Default apps"), words: "browser predeterminadas predefinidas" },
        { page: "startup", name: tr("Startup"), words: "autostart inicio arranque" },
        { page: "accounts", name: tr("Accounts"), words: "user picture password cuentas usuario contrasena contas utilizador senha" },
        { page: "time", name: tr("Time & language"), words: "date clock hora fecha reloj data relogio" },
        { page: "language", name: tr("Language & region"), words: "keyboard idioma teclado regiao" },
        { page: "accessibility", name: tr("Accessibility"), words: "text size animation transparency accesibilidad acessibilidade" },
        { page: "privacy", name: tr("Privacy & security"), words: "privacidad seguridad privacidade seguranca" },
        { page: "updates", name: tr("Windows Update"), words: "upgrade actualizar actualizaciones atualizar atualizacoes" },
        { page: "about", name: tr("About"), words: "system info computer name acerca sistema sobre" }
    ]

    function tr(text: string): string {
        return root.services.i18n.tr(text);
    }

    function plain(text: string): string {
        return text.normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase().trim();
    }

    // Every typed word must begin a word of the page
    function search(query: string): var {
        if (typeof root.services.session?.openSettings !== "function")
            return [];
        const typed = root.plain(query).split(/\s+/);
        if (typed.join("").length < 2)
            return [];
        return root.pages.filter(p => {
            const words = `${root.plain(p.name)} ${p.words}`.split(/[^a-z0-9]+/);
            return typed.every(t => words.some(w => w.startsWith(t)));
        }).map(p => ({ id: "muda-settings", name: p.name, page: p.page }));
    }
}

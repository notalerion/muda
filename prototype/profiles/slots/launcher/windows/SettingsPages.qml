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
        { page: "security", name: tr("Windows Security"), words: "firewall vpn tunnel protection cortafuegos tunel proteccion seguridad tunel protecao seguranca" },
        { page: "credentials", name: tr("Credential Manager"), words: "password keyring wallet saved contrasenas guardadas credenciales administrador senhas credenciais gestor" },
        { page: "activity", name: tr("Activity history"), words: "recent files history archivos recientes historial actividad ficheiros recentes historico atividade" },
        { page: "app-access", name: tr("App permissions"), words: "camera microphone screen permission camara microfono permisos aplicaciones permissoes microfone" },
        { page: "date-time", name: tr("Date & time"), words: "clock zone sync hora fecha zona horaria reloj data fuso horario relogio" },
        { page: "mouse", name: tr("Mouse"), words: "pointer speed raton puntero rato ponteiro" },
        { page: "touchpad", name: tr("Touchpad"), words: "gestures panel tactil gestos" },
        { page: "typing", name: tr("Typing"), words: "keyboard repeat teclado escritura" },
        { page: "pen", name: tr("Pen"), words: "tablet lapiz caneta" },
        { page: "printers", name: tr("Printers & scanners"), words: "printer scanner impresora escaner impressora" },
        { page: "autoplay", name: tr("AutoPlay"), words: "usb drive reproduccion automatica" },
        { page: "device-manager", name: tr("Device Manager"), words: "drivers hardware administrador de dispositivos controladores gestor" },
        { page: "temporary", name: tr("Temporary files"), words: "clean cache temporales limpiar temporarios limpar" },
        { page: "sign-in-options", name: tr("Sign-in options"), words: "password lock fingerprint inicio de sesion contrasena huella palavra-passe" },
        { page: "your-info", name: tr("Your info"), words: "picture photo name foto nombre informacion nome" },
        { page: "other-users", name: tr("Other users"), words: "account family add usuarios cuenta familia utilizadores conta" },
        { page: "focus", name: tr("Focus"), words: "concentration concentracion concentracao" },
        { page: "shared-desk", name: tr("Shared desk"), words: "mouse keyboard computers escritorio compartido partilhado" },
        { page: "known", name: tr("Known screens and places"), words: "monitor projector places pantallas lugares ecras" },
        { page: "controllers", name: tr("Game controllers"), words: "gamepad joystick mando comando" },
        { page: "gaming", name: tr("Gaming"), words: "game mode juegos modo juego jogos" },
        { page: "about", name: tr("About"), words: "system info computer name properties propiedades acerca sistema sobre" }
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

// SPDX-License-Identifier: GPL-3.0-or-later
// Pages of our Settings for the search of every style. A page has the name that the style in use gives it.
import QtQuick
import qs.modules.nexus

QtObject {
    id: root

    required property var session

    // `words` are never shown: what people type, in English, Spanish and Portuguese, without accents
    readonly property var known: [
        { page: "display", words: "screen monitor resolution scale brightness pantalla brillo resolucion ecra tela brilho resolucao" },
        { page: "sound", words: "audio volume speaker microphone sonido volumen altavoz som coluna microfone" },
        { page: "volume-mixer", words: "mezclador volumen misturador" },
        { page: "notifications", words: "do not disturb notificaciones no molestar notificacoes nao incomodar" },
        { page: "power", words: "sleep energy energia bateria suspender" },
        { page: "storage", words: "disk space almacenamiento disco espacio armazenamento espaco" },
        { page: "bluetooth", words: "mouse headphones dispositivos raton auriculares rato auscultadores" },
        { page: "add-device", words: "bluetooth pair emparejar anadir emparelhar adicionar" },
        { page: "network", words: "ethernet red internet rede" },
        { page: "wifi", words: "wifi wireless inalambrica sem fios" },
        { page: "vpn", words: "private network" },
        { page: "hotspot", words: "share tethering compartir zona con cobertura inalambrica partilhar" },
        { page: "multitasking", words: "snap windows alt tab desktops multitarea acoplar ventanas escritorios multitarefa janelas" },
        { page: "clipboard", words: "copy paste history portapapeles copiar pegar historial area de transferencia colar" },
        { page: "personalization", words: "style personalizacion estilo personalizacao" },
        { page: "background", words: "wallpaper fondo fundo papel de parede" },
        { page: "colors", words: "dark light accent mode colores oscuro claro cores escuro" },
        { page: "themes", words: "style temas estilo" },
        { page: "lock-screen", words: "bloqueo bloqueio ecra" },
        { page: "taskbar", words: "barra de tareas tarefas" },
        { page: "fonts", words: "letter fuentes letra tipos fontes" },
        { page: "installed-apps", words: "uninstall remove desinstalar aplicaciones aplicacoes" },
        { page: "default-apps", words: "browser predeterminadas predefinidas" },
        { page: "startup", words: "autostart inicio arranque" },
        { page: "accounts", words: "user picture password cuentas usuario contrasena contas utilizador senha" },
        { page: "time", words: "date clock hora fecha reloj data relogio" },
        { page: "language", words: "keyboard idioma teclado regiao" },
        { page: "accessibility", words: "text size animation transparency accesibilidad acessibilidade" },
        { page: "privacy", words: "privacidad seguridad privacidade seguranca" },
        { page: "updates", words: "upgrade actualizar actualizaciones atualizar atualizacoes" },
        { page: "security", words: "firewall vpn tunnel protection cortafuegos tunel proteccion seguridad tunel protecao seguranca" },
        { page: "credentials", words: "password keyring wallet saved contrasenas guardadas credenciales administrador senhas credenciais gestor" },
        { page: "activity", words: "recent files history archivos recientes historial actividad ficheiros recentes historico atividade" },
        { page: "app-access", words: "camera microphone screen permission camara microfono permisos aplicaciones permissoes microfone" },
        { page: "date-time", words: "clock zone sync hora fecha zona horaria reloj data fuso horario relogio" },
        { page: "mouse", words: "pointer speed raton puntero rato ponteiro" },
        { page: "touchpad", words: "gestures panel tactil gestos" },
        { page: "typing", words: "keyboard repeat teclado escritura" },
        { page: "pen", words: "tablet lapiz caneta" },
        { page: "printers", words: "printer scanner impresora escaner impressora" },
        { page: "autoplay", words: "usb drive reproduccion automatica" },
        { page: "device-manager", words: "drivers hardware administrador de dispositivos controladores gestor" },
        { page: "temporary", words: "clean cache temporales limpiar temporarios limpar" },
        { page: "sign-in-options", words: "password lock fingerprint inicio de sesion contrasena huella palavra-passe" },
        { page: "your-info", words: "picture photo name foto nombre informacion nome" },
        { page: "other-users", words: "account family add usuarios cuenta familia utilizadores conta" },
        { page: "focus", words: "concentration concentracion concentracao" },
        { page: "shared-desk", words: "twindesk mouse keyboard two computers share kvm raton teclado dos ordenadores escritorio compartido rato dois computadores partilhado" },
        { page: "known", words: "monitor projector places pantallas lugares ecras" },
        { page: "controllers", words: "gamepad joystick mando comando" },
        { page: "gaming", words: "game mode juegos modo juego jogos" },
        { page: "near", words: "phone link nearby android iphone send files telefono movil enviar archivos cerca telemovel ficheiros perto" },
        { page: "games", words: "library steam epic lutris juegos biblioteca jogos" },
        { page: "again", words: "restore windows session restart abrir de nuevo ventanas sesion conjuntos janelas sessao" },
        { page: "touch", words: "gesture fingers touchpad corner gestos dedos esquinas activas panel tactil cantos" },
        { page: "lights", words: "keyboard rgb backlight iluminacion luces teclado colores iluminacao luzes" },
        { page: "special-keys", words: "keyboard macro shortcut fn teclas especiales atajo teclado especiais atalho" },
        { page: "hardware", words: "fan cooling temperature driver ventilador ventiladores temperatura controlador ventoinha" },
        { page: "terminal", words: "kitty powershell console consola" },
        { page: "diagnostics", words: "errors crash report bug problem diagnostico errores fallo informe erros falha relatorio" },
        { page: "recovery", words: "restore point go back uninstall update recuperacion restaurar punto recuperacao ponto" },
        { page: "repair", words: "problem fix repair help solucionar problemas reparar ayuda resolver ajuda" },
        { page: "backup", words: "copy restore file history copia de seguridad respaldo restaurar seguranca" },
        { page: "storage-sense", words: "clean automatically sensor de almacenamiento limpiar armazenamento limpar" },
        { page: "update-history", words: "installed packages versions historial de actualizaciones historico atualizacoes" },
        { page: "computer-management", words: "disk services devices administracion de equipos discos servicios gestao do computador servicos" },
        { page: "about", words: "system info computer name properties propiedades acerca sistema sobre" }
    ]

    function plain(text: string): string {
        return text.normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase().trim();
    }

    function shellKey(page: var): string {
        return page.id ?? page.icon;
    }

    // The page a name leads to in this style, null for none: { page, name, icon, words }
    function pageOf(key: string): var {
        const table = SettingsKit.kit?.table ?? null;
        const index = root.session.findSettingsPage(key);
        const page = PageRegistry.pages[index];
        const own = table?.own.find(p => p.index === index || page && p.replaces === page.icon);
        if (own)
            return { page: own.name, name: own.label, icon: own.icon ?? "", words: table.whole ? "" : own.description ?? "" };
        return page && !page.underConstruction && !table?.whole ? { page: root.shellKey(page), name: page.label, icon: page.icon, words: `${page.description} ${page.words ?? ""}` } : null;
    }

    // Every typed word must begin a word of the page. Those with the words in their name come first
    function search(query: string): var {
        const typed = root.plain(query).split(/\s+/);
        if (typed.join("").length < 2)
            return [];
        const table = SettingsKit.kit?.table ?? null;
        const rest = table?.whole ? [] : [...PageRegistry.pages.map(root.shellKey), ...(table?.own ?? []).map(p => p.name)];
        const found = new Map();
        for (const entry of [...root.known, ...rest.map(page => ({ page, words: "" }))]) {
            const page = root.pageOf(entry.page);
            if (!page)
                continue;
            const has = text => {
                const words = root.plain(text).split(/[^a-z0-9]+/);
                return typed.every(t => words.some(w => w.startsWith(t)));
            };
            const named = has(page.name);
            if ((named || has(`${page.name} ${page.words} ${entry.words}`)) && !found.has(page.page))
                found.set(page.page, { id: "muda-settings", page: page.page, name: page.name, icon: page.icon, named });
        }
        return [...found.values()].sort((a, b) => b.named - a.named);
    }
}

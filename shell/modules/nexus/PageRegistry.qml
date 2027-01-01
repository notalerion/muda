pragma Singleton

import QtQuick
import Caelestia.I18n

QtObject {
    id: root

    // `words` are never shown: what people type, in English, Spanish and Portuguese, without accents
    readonly property list<var> pages: [
        { name: "appearance", file: "WallpaperAndStyle.qml", label: Tr.tr("Wallpaper & style"), icon: "palette", category: "appearance", description: Tr.tr("Wallpaper, fonts, colours"), words: Tr.tr("dark light theme blur transparency background") },
        { name: "network", file: "NetworkPage.qml", label: Tr.tr("Network"), icon: "wifi", category: "connectivity", description: Tr.tr("Wi-Fi, ethernet, VPN"), words: `${Tr.tr("internet ip dns proxy")} ethernet red internet rede data usage traffic consumed consumo datos dados wi-fi wifi vpn hotspot mobile dial-up pppoe apn sim cable airplane address dns` },
        { name: "bluetooth", file: "BluetoothPage.qml", label: Tr.tr("Connected devices"), icon: "devices_other", category: "connectivity", noFill: true, description: Tr.tr("Bluetooth, pairing"), words: `${Tr.tr("headphones controller")} mouse headphones dispositivos raton auriculares rato auscultadores phone telephone music sound speaker telefono musica altavoz telefone altifalante pair devices keyboard` },
        { name: "sound", file: "AudioPage.qml", label: Tr.tr("Audio"), icon: "volume_up", category: "connectivity", description: Tr.tr("App volumes, sound devices"), words: `${Tr.tr("microphone speaker equaliser")} audio volume speaker microphone pause music one at a time pausar musica sonido volumen altavoz microfono som coluna microfone mixer output input balance test app` },
        { name: "updates", file: "UpdatesPage.qml", label: Tr.tr("Updates"), icon: "update", category: "system", description: Tr.tr("System, programs, firmware, restore points"), words: "upgrade actualizar actualizaciones atualizar atualizacoes active hours optional firmware aur flatpak pacnew pause update version restore point go back history packages" },
        { name: "plugins", label: Tr.tr("Plugins"), icon: "extension", category: "system", underConstruction: true, description: Tr.tr("Manage plugins") },
        { name: "panels", file: "PanelsPage.qml", label: Tr.tr("Panels"), icon: "dock_to_bottom", category: "shell", description: Tr.tr("Dashboard, taskbar, launcher, sidebar"), words: Tr.tr("bar notifications lock screen tray") },
        { name: "apps", file: "AppsPage.qml", label: Tr.tr("Apps"), icon: "apps", category: "shell", description: Tr.tr("Default apps, favourites, hidden apps"), words: `${Tr.tr("browser terminal store install remove programs")} default installed` },
        { name: "services", file: "ServicesPage.qml", label: Tr.tr("Services"), icon: "build", category: "shell", description: Tr.tr("Poll intervals, lyrics backend") },
        { name: "language", file: "LanguageAndRegion.qml", label: Tr.tr("Language & region"), icon: "globe", category: "shell", description: Tr.tr("UI language, weather location, display units"), words: `${Tr.tr("time date keyboard layout temperature")} accents compose key special letters é ñ ß keyboard idioma teclado regiao layout country format language units temperature` },
        { name: "about", file: "AboutPage.qml", label: Tr.tr("About"), icon: "info", category: "about", description: Tr.tr("System information, credits"), words: "system info computer name properties propiedades acerca sistema sobre" },
        { name: "styles", file: "StylesPage.qml", label: Tr.tr("Styles"), icon: "widgets", category: "appearance", description: Tr.tr("Themes and setups: widgets, wallpaper, colours") },
        { name: "shared-desk", file: "SharedDeskPage.qml", label: Tr.tr("Shared desk"), icon: "devices", category: "connectivity", description: Tr.tr("One mouse and keyboard, files, clipboard"), words: "twindesk two computers share kvm mouse keyboard raton teclado dos ordenadores escritorio compartido rato dois computadores partilhado" },
        { name: "hardware", file: "HardwarePage.qml", label: Tr.tr("Devices & storage"), icon: "hard_drive", category: "system", description: Tr.tr("Drives, printers, mouse, touchpad, storage"), words: `${Tr.tr("keyboard pointer cursor lights fans special keys disks usb")} game controllers gamepads joysticks camera webcam fan cooling temperature driver ventilador ventiladores temperatura controlador ventoinha quiet performance curve laptop add device support` },
        { name: "accounts", file: "AccountsPage.qml", label: Tr.tr("Accounts"), icon: "account_circle", category: "system", description: Tr.tr("Picture, name, password, other users"), words: "user picture password cuentas usuario contrasena contas utilizador senha name sign-in options your info photo camera email automatic fingerprint security key other users add family administrator guest remove" },
        { name: "privacy", file: "PrivacyPage.qml", label: Tr.tr("Privacy"), icon: "shield", category: "system", description: Tr.tr("Recent files, camera, saved passwords"), words: `${Tr.tr("diagnostics errors crash performance report a problem bug feedback idea")} microphone privacidad seguridad privacidade seguranca lock screen recent files camera recording permission passwords keyring credentials` },
        { name: "power", file: "PowerPage.qml", label: Tr.tr("Power"), icon: "coffee", category: "system", description: Tr.tr("Energy saver, keep awake, lid, battery"), words: `${Tr.tr("sleep suspend charge limit")} screen off brightness charger plugged unplugged refresh rate hz brillo cargador brilho carregador sleep timer shutdown later apagar desligar energy energia bateria suspender battery usage consumption drain health capacity cycles worn lock lid button keep awake` },
        { name: "security", file: "SecurityPage.qml", label: Tr.tr("Security"), icon: "security", category: "system", description: Tr.tr("Modes, tunnels, firewall, check of this computer"), words: "firewall vpn tunnel protection cortafuegos tunel proteccion seguridad protecao seguranca kill switch private strict leak vault mode" },
        { name: "care", file: "CarePage.qml", label: Tr.tr("Care"), icon: "healing", category: "system", description: Tr.tr("Repair what is wrong, clean up, backup"), words: "backup copy restore previous versions repair problem wrong troubleshoot sound network bluetooth printer screen updates slow" },
        { name: "near", file: "NearPage.qml", label: Tr.tr("Phone & nearby"), icon: "smartphone", category: "connectivity", description: Tr.tr("Connect a phone, send files nearby"), words: "KDE Connect notifications near devices phone link nearby android iphone send files telefono movil enviar archivos cerca telemovel ficheiros perto bluetooth receive sharing kde connect localsend" },
        { name: "again", file: "AgainPage.qml", label: Tr.tr("Open again & sets"), icon: "history", category: "system", description: Tr.tr("Windows after signing in, programs by one click"), words: "restore reopen closed close by mistake undo reabrir cerrada fechada windows session restart always open here screen desktop program abrir de nuevo ventanas sesion conjuntos janelas sessao after study work game set first start setup questions" },
        { name: "games", file: "GamesPage.qml", label: Tr.tr("Games"), icon: "stadia_controller", category: "system", description: Tr.tr("All games, quiet and speed while one runs"), words: "library steam epic lutris super windows key tap pointer mouse second screen juegos biblioteca tecla jogos gog minecraft covers performance quiet numbers fps frames limit overlay" },
        { name: "touch", file: "TouchPage.qml", label: Tr.tr("Swipes & hot corners"), icon: "swipe", category: "system", description: Tr.tr("Three and four fingers, corners of the screen"), words: "gesture fingers touchpad corner gestos dedos esquinas activas panel tactil cantos three four screen edge" },
        { name: "display", file: "DisplayPage.qml", label: Tr.tr("Display"), icon: "monitor", category: "system", description: Tr.tr("Places, size, resolution, brightness"), words: "screen monitor pointer cursor edge resolution scale brightness adaptive sensor hdr vrr freesync g-sync color profile icc pantalla brillo resolucion ecra tela brilho resolucao refresh rate orientation rotate arrange night light" },
        { name: "captures", file: "CapturesPage.qml", label: Tr.tr("Screenshots & recordings"), icon: "screenshot_monitor", category: "system", description: Tr.tr("Where they are saved"), words: "screenshot snipping recording video folder save location captura pantalla grabacion carpeta guardar ecra gravacao pasta tool screen clipboard" }
    ]

    // One step below another page. `chosen`: about one thing that is chosen on the page above
    readonly property var inner: [
        { name: "volume-mixer", parent: "sound", file: "audio/AppVolumes.qml", label: Tr.tr("App volumes"), words: "mezclador volumen misturador" },
        { name: "notifications", parent: "services", file: "services/NotificationsPage.qml", label: Tr.tr("Notifications"), words: "do not disturb mute silence quiet night times schedule noche horario noite turn off alerts silenciar silencio callar avisos notificaciones no molestar notificacoes nao incomodar let through exception priority important permitir excepcion prioridad excecao prioridade" },
        { name: "known", parent: "services", file: "services/KnownPage.qml", label: Tr.tr("Known screens and places"), words: "monitor projector places laptop keyboard off teclado portatil pantallas lugares ecras tv home school work dock place sound device export known screens" },
        { name: "date-time", parent: "language", file: "language/DateTimePage.qml", label: Tr.tr("Date & time"), words: "clock zone sync hora fecha zona horaria reloj data fuso horario relogio time ntp calendar seconds" },
        { name: "program-keys", parent: "language", file: "language/ProgramKeysPage.qml", label: Tr.tr("Keys for programs"), words: "shortcut hotkey start launch open app atajo tecla abrir programa aplicacion atalho aplicacao" },
        { name: "storage", parent: "hardware", file: "hardware/StoragePage.qml", label: Tr.tr("Storage"), words: "disk space full large big files duplicate duplicates twice same equal copies almacenamiento disco espacio armazenamento espaco storage sense temporary clean cache automatically bin downloads drive partition recycle mount usb" },
        { name: "printers", parent: "hardware", file: "hardware/PrintersPage.qml", label: Tr.tr("Printers"), words: "printer scanner impresora escaner impressora paper duplex both sides papel dos caras frente e verso queue test page size" },
        { name: "mouse", parent: "hardware", file: "hardware/InputPage.qml", label: Tr.tr("Mouse, touchpad, keyboard and pen"), words: "scroll while the wheel is held button hold press autoscroll trackball side buttons desplazar mantener rueda rolar manter roda middle click paste primary selection pegar boton central colar botao do meio hide pointer typing ocultar puntero al escribir esconder ponteiro speed raton rato double" },
        { name: "camera", parent: "hardware", file: "hardware/CameraPage.qml", label: Tr.tr("Camera"), words: "webcam video call picture camara llamada chamada camera" },
        { name: "lights", parent: "hardware", file: "hardware/LightsPage.qml", label: Tr.tr("Lights"), words: "keyboard rgb backlight iluminacion luces teclado colores iluminacao luzes light colour effect zone brightness" },
        { name: "special-keys", parent: "hardware", file: "hardware/SpecialKeysPage.qml", label: Tr.tr("Special keys"), words: "keyboard macro shortcut fn teclas especiales atajo teclado especiais atalho remap row copilot key layout special keys" },
        { name: "controllers", parent: "hardware", file: "hardware/ControllersPage.qml", label: Tr.tr("Game controllers"), words: "gamepad joystick mando comando controller test vibration battery game" },
        { name: "device-manager", parent: "hardware", file: "hardware/DeviceTreePage.qml", label: Tr.tr("Device list"), words: "drivers hardware administrador de dispositivos controladores gestor driver" },
        { name: "hotspot", parent: "network", file: "network/HotspotPage.qml", label: Tr.tr("Mobile hotspot"), words: "share tethering compartir zona con cobertura inalambrica partilhar" },
        { name: "installed-apps", parent: "apps", file: "apps/AllApps.qml", label: Tr.tr("All apps"), words: "uninstall remove desinstalar aplicaciones aplicacoes" },
        { name: "app-details", parent: "apps", file: "apps/AppInfo.qml", label: Tr.tr("App info") },
        { name: "startup", parent: "apps", file: "apps/StartupApps.qml", label: Tr.tr("Startup apps"), words: "autostart inicio arranque apps programs start by themselves startup sign in" },
        { name: "terminal", parent: "apps", file: "apps/TerminalPage.qml", label: Tr.tr("Terminal"), words: "kitty powershell console consola font size opacity transparency cursor" },
        { name: "internet", parent: "privacy", file: "privacy/InternetPage.qml", label: Tr.tr("What asks the internet"), words: "privacy telemetry tracking data sent servers offline privacidad telemetria rastreo datos enviados privacidade rastreio dados internet online" },
        { name: "app-access", parent: "privacy", file: "privacy/AppAccessPage.qml", label: Tr.tr("App permissions"), words: "camera microphone screen permission camara microfono permisos aplicaciones permissoes microfone recording" },
        { name: "credentials", parent: "privacy", file: "privacy/CredentialsPage.qml", label: Tr.tr("Saved passwords"), words: "password keyring wallet saved contrasenas guardadas credenciales administrador senhas credenciais gestor passwords secrets" },
        { name: "diagnostics", parent: "privacy", file: "privacy/DiagnosticsPage.qml", label: Tr.tr("Diagnostics"), words: "errors crash report bug problem diagnostico errores fallo informe erros falha relatorio log performance memory telemetry processor" },
        { name: "backup", parent: "care", file: "care/BackupPage.qml", label: Tr.tr("Backup"), words: "copy restore file history copia de seguridad respaldo restaurar seguranca disk nas server" },
        { name: "recovery", parent: "updates", file: "updates/WaysBackPage.qml", label: Tr.tr("Restore points and ways back"), words: "restore point go back uninstall update recuperacion restaurar punto recuperacao ponto snapshot rollback" },
        { name: "update-history", parent: "updates", file: "updates/HistoryPage.qml", label: Tr.tr("Update history"), words: "installed packages versions historial de actualizaciones historico atualizacoes" },
        { name: "fonts", parent: "appearance", file: "fonts/FontsPage.qml", label: Tr.tr("Fonts"), words: "letter fuentes letra tipos fontes font install remove preview letters" },
        { name: "accessibility", parent: "appearance", file: "wallandstyle/TextPage.qml", label: Tr.tr("Text and pointer"), words: "high contrast theme black white low vision see readable alto contraste blanco negro baja preto branco baixa visao legivel flash screen notification deaf hearing destello pantalla notificacion sordo clarao ecra notificacao surdo mouse keys number pad numpad teclas de raton teclado numerico do rato find pointer locate cursor ctrl encontrar puntero ponteiro colour color blind blindness filter daltonism daltonismo daltonico filtro cor cores red green greyscale grayscale invert text size animation transparency on-screen keyboard accesibilidad en acessibilidade no filters visual effects bigger letters fonts of programs" },
        { name: "taskbar", parent: "panels", file: "panels/TaskbarPanel.qml", label: Tr.tr("Taskbar"), words: "barra de tareas tarefas taskbar clock seconds transparent floating height" },
        { name: "known-networks", parent: "network", file: "network/SavedNetworksPage.qml", label: Tr.tr("Manage known networks") },
        { name: "sound-device", parent: "sound", file: "audio/DevicePage.qml", label: Tr.tr("Sound devices"), words: "balance format test microphone rename headset" },
        { name: "font", parent: "fonts", file: "fonts/FontPage.qml", label: Tr.tr("Font"), chosen: true },
        { name: "restore", parent: "care", file: "care/CopyPage.qml", label: Tr.tr("Restore files"), words: "deleted lost" },
        { name: "versions", parent: "care", file: "care/VersionsPage.qml", label: Tr.tr("Previous versions"), chosen: true },
        { name: "largest", parent: "storage", file: "hardware/LargestPage.qml", label: Tr.tr("Largest files"), words: "big large files disk full space" },
        { name: "same-files", parent: "storage", file: "hardware/SameFilesPage.qml", label: Tr.tr("Files that are there twice"), words: "duplicate duplicates equal same copies photos free up space" }
    ]

    // Other names, and the page that answers to them where a style has none of its own
    readonly property var also: [
        { name: "wallpaper", at: "appearance" },
        { name: "personalization", at: "appearance", words: "style personalizacion estilo personalizacao background wallpaper colors accent colour acento cor dark light themes styles" },
        { name: "background", at: "appearance", words: "wallpaper fondo fundo papel de parede" },
        { name: "colors", at: "appearance", words: "dark light accent mode colores oscuro claro cores escuro color colour acento cor taskbar title bar transparency red" },
        { name: "connectivity", at: "network" },
        { name: "wifi", at: "network", words: "wifi wireless inalambrica sem fios" },
        { name: "ethernet", at: "network" },
        { name: "dial-up", at: "network" },
        { name: "vpn", at: "network", words: "private network" },
        { name: "devices", at: "bluetooth" },
        { name: "add-device", at: "bluetooth", words: "bluetooth pair emparejar anadir emparelhar adicionar add connect headphones" },
        { name: "audio", at: "sound" },
        { name: "shell", at: "panels" },
        { name: "lock-screen", at: "panels", words: "bloqueo bloqueio ecra" },
        { name: "default-apps", at: "apps", words: "browser predeterminadas predefinidas" },
        { name: "region", at: "language" },
        { name: "system", at: "about" },
        { name: "themes", at: "styles", words: "style temas estilo" },
        { name: "gaming", at: "hardware", words: "game mode juegos modo juego jogos controller" },
        { name: "sign-in-options", at: "accounts", words: "password lock fingerprint security key usb fido dynamic walk away phone bloqueo dinamico bloqueio telefono telefone inicio de sesion contrasena huella palavra-passe" },
        { name: "your-info", at: "accounts", words: "picture photo name foto nombre informacion nome" },
        { name: "other-users", at: "accounts", words: "account family add usuarios cuenta familia utilizadores conta" },
        { name: "activity", at: "privacy", words: "recent files history archivos recientes historial actividad ficheiros recentes historico atividade opened clear" },
        { name: "battery", at: "power" },
        { name: "repair", at: "care", words: "problem fix repair help solucionar problemas reparar ayuda resolver ajuda wrong broken internet speed" },
        { name: "time", at: "date-time", words: "date clock hora fecha reloj data relogio region keyboard typing weather units" },
        { name: "temporary", at: "storage", words: "clean cache temporales limpiar temporarios limpar" },
        { name: "storage-sense", at: "storage", words: "clean automatically sensor de almacenamiento limpiar armazenamento limpar" },
        { name: "touchpad", at: "mouse", words: "gestures panel tactil gestos tap scroll" },
        { name: "typing", at: "mouse", words: "keyboard caps num lock capitals mayusculas maiusculas repeat teclado escritura" },
        { name: "pen", at: "mouse", words: "tablet lapiz caneta touch screen touchscreen finger off pantalla tactil ecra tatil" }
    ]

    readonly property var byName: [...root.pages, ...root.inner, ...root.also].reduce((found, e) => Object.assign(found, { [e.name]: e }), {})

    function entry(name: string): var {
        return root.byName[name] ?? null;
    }

    function target(name: string): var {
        const e = root.entry(name);
        const next = e?.at ?? (e?.chosen ? e.parent : "");
        return next ? root.target(next) : e;
    }

    function top(name: string): var {
        const e = root.target(name);
        return e?.parent ? root.top(e.parent) : e;
    }

    function indexOf(name: string): int {
        const page = root.top(name)?.name;
        return root.pages.findIndex(p => page ? p.name === page : p.icon === name);
    }
}

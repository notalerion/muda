// SPDX-License-Identifier: GPL-3.0-or-later
// From: plugins/explorer/explorer.cpp, its part of this subject
#include "words.hpp"

namespace muda {

// --- Names as Windows has them: English, Portuguese, Brazilian Portuguese, Spanish ---

static const QHash<QString, QStringList> &names()
{
    static const QHash<QString, QStringList> table{
        {"new_menu", {"New", "Novo", "Novo", "Nuevo"}},
        {"sort", {"Sort", "Ordenar", "Classificar", "Ordenar"}},
        {"view_mode", {"View", "Ver", "Visualizar", "Ver"}},
        {"edit_cut", {"Cut", "Cortar", "Recortar", "Cortar"}},
        {"edit_copy", {"Copy", "Copiar", "Copiar", "Copiar"}},
        {"edit_paste", {"Paste", "Colar", "Colar", "Pegar"}},
        {"renamefile", {"Rename", "Mudar o nome", "Renomear", "Cambiar nombre"}},
        {"movetotrash", {"Delete", "Eliminar", "Excluir", "Eliminar"}},
        {"open_in_new_tab", {"Open in new tab", "Abrir num novo separador", "Abrir em uma nova guia", "Abrir en una pestaña nueva"}},
        {"open_in_new_tabs", {"Open in new tabs", "Abrir em novos separadores", "Abrir em novas guias", "Abrir en pestañas nuevas"}},
        {"open_in_new_window", {"Open in new window", "Abrir numa nova janela", "Abrir em uma nova janela", "Abrir en una ventana nueva"}},
        {"copy_location", {"Copy as path", "Copiar como caminho", "Copiar como caminho", "Copiar como ruta de acceso"}},
        {"open_terminal_here", {"Open in Terminal", "Abrir no Terminal", "Abrir no Terminal", "Abrir en Terminal"}},
        {"properties", {"Properties", "Propriedades", "Propriedades", "Propiedades"}},
        {"open", {"Open", "Abrir", "Abrir", "Abrir"}},
        {"modified", {"Date modified", "Data de modificação", "Data de modificação", "Fecha de modificación"}},
        {"home", {"Home", "Base", "Início", "Inicio"}},
        {"quick", {"Quick access", "Acesso rápido", "Acesso rápido", "Acceso rápido"}},
        {"recent", {"Recent", "Recentes", "Recentes", "Recientes"}},
        {"local", {"Stored locally", "Armazenado localmente", "Armazenado localmente", "Almacenado localmente"}},
        {"pc", {"This PC", "Este PC", "Este Computador", "Este equipo"}},
        {"disk", {"Local Disk (C:)", "Disco Local (C:)", "Disco Local (C:)", "Disco local (C:)"}},
        {"system", {"System", "Sistema", "Sistema", "Sistema"}},
        {"folders", {"Folders", "Pastas", "Pastas", "Carpetas"}},
        {"drives", {"Devices and drives", "Dispositivos e unidades", "Dispositivos e unidades", "Dispositivos y unidades"}},
        {"network", {"Network locations", "Localizações de rede", "Locais de rede", "Ubicaciones de red"}},
        {"free", {"%1 free of %2", "%1 livres de %2", "%1 livres de %2", "%1 disponibles de %2"}},
        {"openwith", {"Open with", "Abrir com", "Abrir com", "Abrir con"}},
        {"share", {"Share", "Partilhar", "Compartilhar", "Compartir"}},
        {"tools", {"File tools", "Ferramentas de ficheiros", "Ferramentas de arquivos", "Herramientas de archivos"}},
        {"refresh", {"Refresh", "Atualizar", "Atualizar", "Actualizar"}},
        {"more", {"Show more options", "Mostrar mais opções", "Mostrar mais opções", "Mostrar más opciones"}},
        {"eject", {"Eject", "Ejetar", "Ejetar", "Expulsar"}},
        {"format", {"Format…", "Formatar…", "Formatar…", "Formatear…"}},
        {"photos", {"Bring the new photos over…", "Trazer as fotografias novas…", "Trazer as fotos novas…", "Traer las fotos nuevas…"}},
        {"search", {"Search %1", "Procurar em %1", "Pesquisar em %1", "Buscar en %1"}},
        {"newtab", {"Add new tab", "Adicionar novo separador", "Adicionar nova guia", "Agregar nueva pestaña"}},
    };
    return table;
}

int language()
{
    static const int column = [] {
        const QString l = QLocale::system().uiLanguages().value(0).replace('_', '-');
        return l.startsWith("pt-BR") ? 2 : l.startsWith("pt") ? 1 : l.startsWith("es") ? 3 : l.startsWith("en") || l == "C" ? 0 : -1;
    }();
    return column;
}

QString name(const QString &key) { return names().value(key).value(qMax(0, language())); }

// The label of a disk is often the name of the system on it: no window shows that. The disk keeps its label
QString neutral(const QString &label)
{
    static const QStringList real = [] {
        QStringList out{QSysInfo::prettyProductName(), QSysInfo::productType(), QSysInfo::machineHostName()};
        QSettings os(QStringLiteral("/etc/os-release"), QSettings::IniFormat);
        out << os.value("NAME").toString() << os.value("ID").toString();
        out.removeIf([](const QString &s) { return s.size() < 3; });
        return out;
    }();
    for (const QString &r : real)
        if (label.contains(r, Qt::CaseInsensitive)) return rootName().section(" (", 0, 0);
    return label;
}

void rename(QAction *action)
{
    if (action && language() >= 0 && names().contains(action->objectName()) && action->text().remove('&') != name(action->objectName()))
        action->setText(name(action->objectName()));
}

} // namespace muda

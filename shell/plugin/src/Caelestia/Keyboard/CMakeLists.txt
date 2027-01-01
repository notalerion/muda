find_package(Qt6 REQUIRED COMPONENTS WaylandClient WaylandScannerTools)
pkg_check_modules(Xkb IMPORTED_TARGET xkbcommon REQUIRED)

qml_module(caelestia-keyboard
    URI Caelestia.Keyboard
    SOURCES
        virtualkeyboard.cpp
        virtualpointer.cpp
    LIBRARIES
        Qt::Gui
        Qt::WaylandClient
        PkgConfig::Wayland
        PkgConfig::Xkb
)

qt_generate_wayland_protocol_client_sources(caelestia-keyboard
    PRIVATE_CODE
    FILES
        "${CMAKE_CURRENT_SOURCE_DIR}/virtual-keyboard-unstable-v1.xml"
        "${CMAKE_CURRENT_SOURCE_DIR}/input-method-unstable-v2.xml"
        "${CMAKE_CURRENT_SOURCE_DIR}/wlr-virtual-pointer-unstable-v1.xml"
)

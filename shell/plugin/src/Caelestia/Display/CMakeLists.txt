find_package(Qt6 REQUIRED COMPONENTS WaylandClient WaylandScannerTools)

qml_module(caelestia-display
    URI Caelestia.Display
    SOURCES
        colourmatrix.cpp
    LIBRARIES
        Qt::Gui
        Qt::WaylandClient
        PkgConfig::Wayland
)

qt_generate_wayland_protocol_client_sources(caelestia-display
    PRIVATE_CODE
    FILES
        "${CMAKE_CURRENT_SOURCE_DIR}/hyprland-ctm-control-v1.xml"
)

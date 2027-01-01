set(audio_sources)
set(audio_libraries)
if(CAELESTIA_AUDIO_ANALYSIS)
    list(APPEND audio_sources
        audiocollector.cpp
    )
    list(APPEND audio_libraries
        PkgConfig::Pipewire
        PkgConfig::Aubio
        PkgConfig::Cava
    )
endif()

qml_module(caelestia-services
    URI Caelestia.Services
    SOURCES
        service.cpp
        serviceref.cpp
        beattracker.cpp
        audioprovider.cpp
        cavaprovider.cpp
        ${audio_sources}
        tickingservice.cpp
        sensorslib.cpp
        cpu.cpp
        gpu.cpp
        memory.cpp
        diskinfo.cpp
        storage.cpp
        lyriccandidate.hpp
        lyriclines.cpp
        lyrics.cpp
        lyricsnet.cpp
        lyricsstore.cpp
        sessionmanager.cpp
        powermanager.cpp
        buswatch.cpp
        launcherentries.cpp
        networkusage.cpp
        hyprdevices.cpp
        hyprextras.cpp
        recorder.cpp
    LIBRARIES
        Qt::Concurrent
        Qt::DBus
        Qt::Network
        ${audio_libraries}
        Sensors::Sensors
        caelestia::caelestia
        caelestia-util
        caelestia-core
        caelestia-config
    DEPENDENCIES
        Caelestia
        Caelestia.Config
)

if(CAELESTIA_AUDIO_ANALYSIS)
    target_compile_definitions(caelestia-services PRIVATE CAELESTIA_AUDIO_ANALYSIS)
endif()

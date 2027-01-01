add_library(caelestia-pch INTERFACE)
target_precompile_headers(caelestia-pch INTERFACE
    "$<$<COMPILE_LANGUAGE:CXX>:<qobject.h$<ANGLE-R>>"
    "$<$<COMPILE_LANGUAGE:CXX>:<qqmlintegration.h$<ANGLE-R>>"
    "$<$<COMPILE_LANGUAGE:CXX>:<qstring.h$<ANGLE-R>>"
    "$<$<COMPILE_LANGUAGE:CXX>:<qqmlengine.h$<ANGLE-R>>"
    "$<$<COMPILE_LANGUAGE:CXX>:<qloggingcategory.h$<ANGLE-R>>"
    "$<$<COMPILE_LANGUAGE:CXX>:<qvariant.h$<ANGLE-R>>"
    "$<$<COMPILE_LANGUAGE:CXX>:<qtimer.h$<ANGLE-R>>"
    "$<$<COMPILE_LANGUAGE:CXX>:<qdir.h$<ANGLE-R>>"
    "$<$<COMPILE_LANGUAGE:CXX>:<qlist.h$<ANGLE-R>>"
    "$<$<COMPILE_LANGUAGE:CXX>:<qstringlist.h$<ANGLE-R>>"
    "$<$<COMPILE_LANGUAGE:CXX>:<qpointer.h$<ANGLE-R>>"
)

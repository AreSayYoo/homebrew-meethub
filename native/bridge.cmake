enable_language(OBJCXX)
add_library(MeetHubCEF SHARED MeetHubCEF.mm)
target_include_directories(MeetHubCEF PRIVATE "${CMAKE_CURRENT_SOURCE_DIR}")
set_target_properties(MeetHubCEF PROPERTIES OBJCXX_STANDARD 20 OBJCXX_STANDARD_REQUIRED YES OUTPUT_NAME MeetHubCEF)
target_compile_options(MeetHubCEF PRIVATE -fobjc-arc)
target_compile_definitions(MeetHubCEF PRIVATE CEF_USE_SANDBOX)
target_link_libraries(MeetHubCEF PRIVATE libcef_dll_wrapper ${CEF_STANDARD_LIBS})

# The final packaging script signs the bridge after copying it into MeetHub.app.
# Avoid Xcode's inherited empty signing identity for this dynamic-library target.
set_target_properties(MeetHubCEF PROPERTIES
    XCODE_ATTRIBUTE_CODE_SIGNING_ALLOWED "NO"
    XCODE_ATTRIBUTE_CODE_SIGNING_REQUIRED "NO")

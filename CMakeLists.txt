# SPDX-License-Identifier: MIT
cmake_minimum_required(VERSION 3.21)
project(gimbot VERSION 0.1.0 LANGUAGES CXX)
# The full version, including any pre-release part. project() only accepts
# numbers, so this is what the app, the installer and the package use.
set(GIMBOT_VERSION "0.1.0-beta.26")
if(NOT GIMBOT_VERSION MATCHES "^${PROJECT_VERSION}(-[0-9A-Za-z.]+)?$")
    message(FATAL_ERROR "GIMBOT_VERSION (${GIMBOT_VERSION}) must start with the project version (${PROJECT_VERSION})")
endif()

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
include(GNUInstallDirs)

option(BUILD_GUI "Build the desktop app (otherwise only gimbotctl)" ON)
option(WITH_KDE "Use KDE Frameworks for the tray, global shortcuts and crash reports when found" ON)
set(GIMBOT_MIN_QT 6.8 CACHE STRING "Oldest Qt 6 version to accept")
option(GIMBOT_REPO_PRIVATE "The GitHub repository is private (changes the bug report warning)" OFF)
set(GIMBOT_REPO "Matt-B-007/Gimbot" CACHE STRING "GitHub owner/repo, used for update checks and bug reports (e.g. alex/gimbot)")
set(OBSBOT_SDK_DIR "" CACHE PATH "Path to the extracted OBSBOT SDK (the folder containing include/ and linux/)")

# ---------------------------------------------------------------- OBSBOT SDK
# Without the SDK, Gimbot still builds with only the simulated camera. This is
# for automatic builds and contributors; a real install needs the SDK.
set(GIMBOT_HAVE_SDK OFF)
if(OBSBOT_SDK_DIR AND EXISTS "${OBSBOT_SDK_DIR}/include/dev/devs.hpp")
    set(GIMBOT_HAVE_SDK ON)
elseif(OBSBOT_SDK_DIR)
    message(FATAL_ERROR "OBSBOT_SDK_DIR=${OBSBOT_SDK_DIR} doesn't contain include/dev/devs.hpp")
else()
    message(WARNING "OBSBOT_SDK_DIR not set: building with the simulated camera only. "
                    "Pass -DOBSBOT_SDK_DIR=/path/to/libdev_v2.1.0_8 for real cameras.")
endif()

set(GIMBOT_SDK_VERSION "none")
if(GIMBOT_HAVE_SDK)
    if(CMAKE_SYSTEM_PROCESSOR MATCHES "aarch64|arm64")
        set(_sdk_arch arm64-release)
    else()
        set(_sdk_arch x86_64-release)
    endif()
    set(_sdk_libdir "${OBSBOT_SDK_DIR}/linux/${_sdk_arch}")

    # The zip ships copies instead of symlinks, and libdev.so is an older
    # build. Use the newest versioned file, whose SONAME matches its name.
    file(GLOB _sdk_libs "${_sdk_libdir}/libdev.so.*.*.*")
    if(NOT _sdk_libs)
        message(FATAL_ERROR "No libdev.so.X.Y.Z found in ${_sdk_libdir}")
    endif()
    list(SORT _sdk_libs COMPARE NATURAL ORDER DESCENDING)
    list(GET _sdk_libs 0 OBSBOT_SDK_LIB)
    get_filename_component(OBSBOT_SDK_LIB_NAME "${OBSBOT_SDK_LIB}" NAME)

    # The SDK version, from its folder name (libdev_v2.1.0_8 -> 2.1.0_8).
    get_filename_component(_sdk_folder "${OBSBOT_SDK_DIR}" NAME)
    string(REGEX REPLACE "^libdev_v?" "" GIMBOT_SDK_VERSION "${_sdk_folder}")
    message(STATUS "OBSBOT SDK ${GIMBOT_SDK_VERSION}: ${OBSBOT_SDK_LIB}")

    add_library(obsbot::dev SHARED IMPORTED)
    set_target_properties(obsbot::dev PROPERTIES
        IMPORTED_LOCATION "${OBSBOT_SDK_LIB}"
        IMPORTED_SONAME "${OBSBOT_SDK_LIB_NAME}"
        INTERFACE_INCLUDE_DIRECTORIES "${OBSBOT_SDK_DIR}/include")

    # The SDK is installed privately next to our binaries.
    set(GIMBOT_PRIVATE_LIBDIR "${CMAKE_INSTALL_LIBDIR}/gimbot")
    set(CMAKE_INSTALL_RPATH "$ORIGIN/../${GIMBOT_PRIVATE_LIBDIR}")
    set(CMAKE_BUILD_RPATH "${_sdk_libdir}")
    install(FILES "${OBSBOT_SDK_LIB}" DESTINATION "${GIMBOT_PRIVATE_LIBDIR}")
endif()

# ---------------------------------------------------------------- camera layer + gimbotctl
find_package(Qt6 ${GIMBOT_MIN_QT} REQUIRED COMPONENTS Core DBus)

add_library(gimbotcore STATIC
    src/core/camera.hpp src/core/camera.cpp
    src/core/fake_camera.cpp
    src/core/commands.hpp src/core/commands.cpp)
target_include_directories(gimbotcore PUBLIC src/core)
if(GIMBOT_HAVE_SDK)
    target_sources(gimbotcore PRIVATE src/core/sdk_camera.cpp)
    target_link_libraries(gimbotcore PUBLIC obsbot::dev)
else()
    target_sources(gimbotcore PRIVATE src/core/no_sdk.cpp)
endif()
# Warnings, and with GIMBOT_WERROR (CI and scripts/check.sh) warnings fail the
# build. Deprecation warnings stay warnings: they depend on the Qt version,
# and Arch always has the newest.
option(GIMBOT_WERROR "Treat compiler warnings as errors" OFF)
set(GIMBOT_WARNINGS -Wall -Wextra -Wno-unused-parameter)
if(GIMBOT_WERROR)
    list(APPEND GIMBOT_WARNINGS -Werror -Wno-error=deprecated-declarations)
endif()
target_compile_options(gimbotcore PRIVATE ${GIMBOT_WARNINGS})

add_executable(gimbotctl src/cli/main.cpp)
target_link_libraries(gimbotctl PRIVATE gimbotcore Qt6::Core Qt6::DBus)
install(TARGETS gimbotctl RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})

install(FILES data/60-obsbot.rules DESTINATION ${CMAKE_INSTALL_PREFIX}/lib/udev/rules.d)

# The installer doubles as the updater the app runs ("Update now").
file(READ install.sh _installer)
if(GIMBOT_REPO)
    string(REGEX REPLACE "DEFAULT_REPO=\"[^\"]*\"" "DEFAULT_REPO=\"${GIMBOT_REPO}\"" _installer "${_installer}")
endif()
file(WRITE ${CMAKE_CURRENT_BINARY_DIR}/gimbot-update "${_installer}")
install(PROGRAMS ${CMAKE_CURRENT_BINARY_DIR}/gimbot-update DESTINATION ${CMAKE_INSTALL_BINDIR})

# ---------------------------------------------------------------- desktop app
if(BUILD_GUI)
    find_package(Qt6 ${GIMBOT_MIN_QT} REQUIRED COMPONENTS Gui Widgets Network Svg Qml Quick QuickControls2 Multimedia)
    qt_standard_project_setup()

    set(GIMBOT_HAVE_KF6 OFF)
    set(GIMBOT_KDE_STATUS "turned off when built (WITH_KDE=OFF)") # shown in bug reports
    if(WITH_KDE)
        # Each framework ships its own CMake package (KF6CoreAddons, ...).
        set(_kf_missing "")
        foreach(_kf IN ITEMS CoreAddons Crash GlobalAccel StatusNotifierItem)
            find_package(KF6${_kf} 6.0 QUIET CONFIG)
            if(KF6${_kf}_FOUND)
                message(STATUS "Found KF6${_kf} ${KF6${_kf}_VERSION}")
            else()
                list(APPEND _kf_missing "KF6${_kf}")
            endif()
        endforeach()
        if(NOT _kf_missing)
            # Compile a small program that makes exactly the KDE calls Gimbot
            # makes. If this system's KDE Frameworks differ, build without the
            # integration instead of failing.
            include(CheckCXXSourceCompiles)
            set(CMAKE_REQUIRED_LIBRARIES KF6::CoreAddons KF6::Crash KF6::GlobalAccel KF6::StatusNotifierItem
                                         Qt6::Widgets)
            set(CMAKE_REQUIRED_FLAGS "-std=c++20 -fPIC")
            unset(GIMBOT_KF6_WORKS CACHE) # re-test on every configure, so a fixed system is noticed
            check_cxx_source_compiles([=[
                #include <KAboutData>
                #include <KCrash>
                #include <KGlobalAccel>
                #include <KStatusNotifierItem>
                #include <QAction>
                #include <QApplication>
                #include <QMenu>
                int main(int argc, char **argv) {
                    QApplication app(argc, argv);
                    KAboutData about(QStringLiteral("gimbot"), QStringLiteral("Gimbot"), QStringLiteral("1"),
                                     QStringLiteral("x"), KAboutLicense::MIT);
                    about.setHomepage(QStringLiteral("https://example.org"));
                    about.setBugAddress(QByteArray("https://example.org/issues"));
                    KAboutData::setApplicationData(about);
                    KCrash::initialize();
                    auto *sni = new KStatusNotifierItem(QStringLiteral("gimbot"), &app);
                    sni->setTitle(QStringLiteral("Gimbot"));
                    sni->setIconByName(QStringLiteral("gimbot-symbolic"));
                    sni->setCategory(KStatusNotifierItem::Hardware);
                    sni->setStatus(KStatusNotifierItem::Active);
                    sni->setStandardActionsEnabled(false);
                    sni->setContextMenu(new QMenu);
                    QObject::connect(sni, &KStatusNotifierItem::activateRequested, &app, [](bool, const QPoint &) {});
                    auto *a = new QAction(QStringLiteral("x"), &app);
                    a->setObjectName(QStringLiteral("x"));
                    a->setProperty("componentName", QStringLiteral("gimbot"));
                    KGlobalAccel::self()->setGlobalShortcut(a, QList<QKeySequence>{});
                    return 0;
                }]=] GIMBOT_KF6_WORKS)
            unset(CMAKE_REQUIRED_LIBRARIES)
            unset(CMAKE_REQUIRED_FLAGS)
            if(GIMBOT_KF6_WORKS)
                set(GIMBOT_HAVE_KF6 ON)
                set(GIMBOT_KDE_STATUS "KF6 ${KF6CoreAddons_VERSION}")
            else()
                set(GIMBOT_KDE_STATUS "KDE Frameworks found, but the test program didn't build")
                message(WARNING "KDE Frameworks found, but the test program didn't build; continuing without KDE integration. "
                                "See CMakeFiles/CMakeConfigureLog.yaml for why.")
            endif()
        else()
            list(JOIN _kf_missing ", " _kf_missing_text)
            set(GIMBOT_KDE_STATUS "missing when built: ${_kf_missing_text}")
            message(STATUS "KDE Frameworks not found: ${_kf_missing_text}")
        endif()
    endif()
    # KDE's layer-shell library puts the tray remote beside the tray on Plasma
    # (Wayland), where a window can't place itself. Without it, the remote is
    # an ordinary small window.
    set(GIMBOT_HAVE_LAYERSHELL OFF)
    if(WITH_KDE)
        find_package(LayerShellQt 6.0 QUIET CONFIG)
        if(LayerShellQt_FOUND)
            include(CheckCXXSourceCompiles)
            set(CMAKE_REQUIRED_LIBRARIES LayerShellQt::Interface Qt6::Gui)
            set(CMAKE_REQUIRED_FLAGS "-std=c++20 -fPIC")
            unset(GIMBOT_LAYERSHELL_WORKS CACHE)
            check_cxx_source_compiles([=[
                #include <LayerShellQt/Window>
                #include <QGuiApplication>
                #include <QWindow>
                int main(int argc, char **argv) {
                    QGuiApplication app(argc, argv);
                    QWindow w;
                    auto *l = LayerShellQt::Window::get(&w);
                    l->setLayer(LayerShellQt::Window::LayerTop);
                    l->setAnchors({LayerShellQt::Window::AnchorBottom, LayerShellQt::Window::AnchorRight});
                    l->setMargins(QMargins(8, 8, 8, 8));
                    l->setKeyboardInteractivity(LayerShellQt::Window::KeyboardInteractivityOnDemand);
                    l->setScope(QStringLiteral("gimbot-remote"));
                    return 0;
                }]=] GIMBOT_LAYERSHELL_WORKS)
            unset(CMAKE_REQUIRED_LIBRARIES)
            unset(CMAKE_REQUIRED_FLAGS)
            if(GIMBOT_LAYERSHELL_WORKS)
                set(GIMBOT_HAVE_LAYERSHELL ON)
            endif()
        endif()
    endif()
    message(STATUS "Remote beside the tray on Wayland (LayerShellQt): ${GIMBOT_HAVE_LAYERSHELL}")
    message(STATUS "KDE Frameworks integration: ${GIMBOT_HAVE_KF6} (${GIMBOT_KDE_STATUS})")

    qt_add_executable(gimbot
        src/app/main.cpp
        src/app/controller.cpp src/app/controller.hpp src/app/controller_internal.hpp src/app/controller_settings.cpp src/app/controller_motion.cpp src/app/controller_presets.cpp
        src/app/worker.cpp src/app/worker.hpp
        src/app/logger.cpp src/app/logger.hpp
        src/app/updater.cpp src/app/updater.hpp
        src/app/platform.cpp src/app/platform.hpp
        src/app/trayicon.cpp src/app/trayicon.hpp
        src/app/redact.cpp src/app/redact.hpp
        src/app/qmlsingletons.cpp src/app/qmlsingletons.hpp
        src/app/previewformat.cpp src/app/previewformat.hpp
        src/app/settingsstore.cpp src/app/settingsstore.hpp
        src/app/crashlog.cpp src/app/crashlog.hpp
        src/app/selftest.cpp src/app/selftest.hpp
        src/app/directvideo.cpp src/app/directvideo.hpp
        src/app/framedecode.cpp src/app/framedecode.hpp
        src/app/camerauser.cpp src/app/camerauser.hpp)

    set_source_files_properties(qml/Theme.qml qml/Highlight.qml qml/Keyboard.qml qml/Names.qml PROPERTIES QT_QML_SINGLETON_TYPE TRUE)
    # Place every QML file and asset at the module's root (not under qml/),
    # so files in the module see Theme as the shared singleton.
    file(GLOB _gimbot_qml_assets RELATIVE ${CMAKE_CURRENT_SOURCE_DIR}
         qml/*.qml qml/icons/* qml/fonts/*.ttf)
    foreach(_f IN LISTS _gimbot_qml_assets)
        string(REGEX REPLACE "^qml/" "" _alias "${_f}")
        set_source_files_properties(${_f} PROPERTIES QT_RESOURCE_ALIAS "${_alias}")
    endforeach()
    qt_add_qml_module(gimbot
        URI Gimbot
        VERSION 1.0
        RESOURCE_PREFIX /qt/qml
        QML_FILES
            qml/Main.qml qml/Theme.qml
            qml/StudioPage.qml qml/SettingsPage.qml qml/SettingsCamera.qml qml/SettingsTracking.qml qml/SettingsSleep.qml qml/SettingsGimbot.qml qml/SettingsSection.qml qml/SettingsFact.qml qml/SettingsLabel.qml qml/ConnectPage.qml
            qml/TopBar.qml qml/Preview.qml qml/PreviewStatePanel.qml qml/PreviewQualityMenu.qml qml/PreviewDock.qml qml/PreviewLockButton.qml qml/PresetStrip.qml
            qml/AimCard.qml qml/TrackingCard.qml qml/ImageCard.qml qml/Banner.qml
            qml/CommandPalette.qml qml/ReportDialog.qml qml/AboutDialog.qml
            qml/NameDialog.qml qml/ConfirmDialog.qml qml/UpdateDialog.qml qml/Sheet.qml qml/Toasts.qml
            qml/NavRail.qml qml/SleepPicturePicker.qml qml/AimPad.qml qml/GlideSelect.qml qml/ZoneOverlay.qml qml/ZoneRangeBar.qml qml/ZonePanel.qml qml/Icon.qml qml/IconShape.qml qml/Btn.qml qml/Brackets.qml qml/Glow.qml qml/IconBtn.qml qml/Segmented.qml qml/Toggle.qml
            qml/SliderRow.qml qml/Select.qml qml/Card.qml qml/SettingRow.qml qml/Field.qml
            qml/Kbd.qml qml/StyledMenu.qml qml/AbstractButtonLike.qml
            qml/Tip.qml qml/MenuEntry.qml qml/MenuLine.qml qml/PictureNotices.qml qml/InfoTip.qml qml/ZoomSpeedRow.qml qml/SteeringSpeedRow.qml qml/SetupCard.qml qml/SteerKeys.qml qml/RemoteWindow.qml qml/FollowMark.qml qml/CameraChip.qml qml/Highlight.qml qml/Keyboard.qml qml/Names.qml qml/Flash.qml qml/EveryAppMark.qml qml/AlsoLink.qml qml/FirstRun.qml qml/Tour.qml
            qml/DirectionCheck.qml qml/UninstallDialog.qml qml/ShortcutsDialog.qml
        RESOURCES
            qml/icons/gimbot.svg
            qml/fonts/Inter-Regular.ttf qml/fonts/Inter-Medium.ttf
            qml/fonts/Inter-SemiBold.ttf qml/fonts/Inter-Bold.ttf qml/fonts/SpaceGrotesk-SemiBold.ttf)

    # The QML type registrations include the singletons' headers by name.
    target_include_directories(gimbot PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/src/app)
    target_link_libraries(gimbot PRIVATE gimbotcore
        Qt6::Core Qt6::Gui Qt6::Widgets Qt6::Network Qt6::DBus
        Qt6::Svg Qt6::Qml Qt6::Quick Qt6::QuickControls2 Qt6::Multimedia)
    target_compile_definitions(gimbot PRIVATE
        GIMBOT_VERSION="${GIMBOT_VERSION}"
        GIMBOT_SDK_VERSION="${GIMBOT_SDK_VERSION}"
        GIMBOT_REPO="${GIMBOT_REPO}"
        GIMBOT_KDE_STATUS="${GIMBOT_KDE_STATUS}"
        GIMBOT_LIBDIR="${CMAKE_INSTALL_FULL_LIBDIR}")
    if(GIMBOT_HAVE_SDK)
        target_compile_definitions(gimbot PRIVATE GIMBOT_HAVE_SDK)
    endif()
    if(GIMBOT_REPO_PRIVATE)
        target_compile_definitions(gimbot PRIVATE GIMBOT_REPO_PRIVATE)
    endif()
    target_compile_options(gimbot PRIVATE ${GIMBOT_WARNINGS})
    if(GIMBOT_HAVE_KF6)
        target_link_libraries(gimbot PRIVATE KF6::CoreAddons KF6::Crash KF6::GlobalAccel KF6::StatusNotifierItem)
        target_compile_definitions(gimbot PRIVATE GIMBOT_HAVE_KF6)
    endif()

    if(GIMBOT_HAVE_LAYERSHELL)
        target_link_libraries(gimbot PRIVATE LayerShellQt::Interface)
        target_compile_definitions(gimbot PRIVATE GIMBOT_HAVE_LAYERSHELL)
    endif()

    install(TARGETS gimbot RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
    install(FILES data/io.github.Matt_B_007.Gimbot.desktop DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)
    install(FILES data/io.github.Matt_B_007.Gimbot.metainfo.xml DESTINATION ${CMAKE_INSTALL_DATADIR}/metainfo)
    install(FILES data/icons/gimbot.svg DESTINATION ${CMAKE_INSTALL_DATADIR}/icons/hicolor/scalable/apps)
    install(FILES data/icons/gimbot-symbolic.svg DESTINATION ${CMAKE_INSTALL_DATADIR}/icons/hicolor/symbolic/apps)
    install(DIRECTORY data/icons/hicolor/ DESTINATION ${CMAKE_INSTALL_DATADIR}/icons/hicolor)
    install(FILES data/io.github.Matt_B_007.Gimbot.service DESTINATION ${CMAKE_INSTALL_DATADIR}/dbus-1/services)
endif()

# ---------------------------------------------------------------- tests
include(CTest)
if(BUILD_TESTING)
    find_package(Qt6 ${GIMBOT_MIN_QT} REQUIRED COMPONENTS Test)
    add_executable(gimbot_tests tests/test_core.cpp src/app/updater.cpp src/app/previewformat.cpp
        src/app/settingsstore.cpp)
    target_include_directories(gimbot_tests PRIVATE src/app)
    target_link_libraries(gimbot_tests PRIVATE gimbotcore Qt6::Core Qt6::Network Qt6::Qml Qt6::Test)
    target_compile_options(gimbot_tests PRIVATE ${GIMBOT_WARNINGS})
    add_test(NAME gimbot_tests COMMAND gimbot_tests)
    add_test(NAME web_addresses COMMAND bash ${CMAKE_CURRENT_SOURCE_DIR}/tests/check_urls.sh ${CMAKE_CURRENT_SOURCE_DIR})
    if(BUILD_GUI)
        add_executable(gimbot_controller_tests tests/test_controller.cpp
            src/app/controller.cpp src/app/controller_settings.cpp src/app/controller_motion.cpp src/app/controller_presets.cpp
            src/app/worker.cpp src/app/logger.cpp src/app/settingsstore.cpp)
        target_include_directories(gimbot_controller_tests PRIVATE src/app)
        target_link_libraries(gimbot_controller_tests PRIVATE gimbotcore Qt6::Core Qt6::Gui Qt6::Qml Qt6::Test)
        set_target_properties(gimbot_controller_tests PROPERTIES AUTOMOC ON)
        target_compile_options(gimbot_controller_tests PRIVATE ${GIMBOT_WARNINGS})
        add_test(NAME gimbot_controller_tests COMMAND gimbot_controller_tests)
        set_tests_properties(gimbot_controller_tests PROPERTIES ENVIRONMENT "QT_QPA_PLATFORM=offscreen")

        # Theme contrast, tray icon states and report redaction.
        add_executable(gimbot_ui_tests tests/test_ui.cpp src/app/trayicon.cpp src/app/redact.cpp src/app/framedecode.cpp
            src/app/directvideo.cpp src/app/directvideo.hpp src/app/camerauser.cpp src/app/camerauser.hpp)
        target_include_directories(gimbot_ui_tests PRIVATE src/app)
        target_compile_definitions(gimbot_ui_tests PRIVATE GIMBOT_SOURCE_DIR="${CMAKE_CURRENT_SOURCE_DIR}")
        target_link_libraries(gimbot_ui_tests PRIVATE Qt6::Core Qt6::Gui Qt6::Qml Qt6::Quick Qt6::Multimedia Qt6::Test)
        set_target_properties(gimbot_ui_tests PROPERTIES AUTOMOC ON)
        target_compile_options(gimbot_ui_tests PRIVATE ${GIMBOT_WARNINGS})
        add_test(NAME gimbot_ui_tests COMMAND gimbot_ui_tests)
        set_tests_properties(gimbot_ui_tests PROPERTIES ENVIRONMENT "QT_QPA_PLATFORM=offscreen")
    endif()
endif()

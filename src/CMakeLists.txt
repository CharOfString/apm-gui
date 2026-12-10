# Copyright (C) 2026 CharOfString <root@charofstring.cc>
# SPDX-License-Identifier: GPL-3.0-or-later
#
# This program is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.
#
# This program is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
# GNU General Public License for more details.
#
# You should have received a copy of the GNU General Public License
# along with this program.  If not, see <https://www.gnu.org/licenses/>.
# -----------------------------------------------------------------------------
# Alternative CMake build file for source module.

qt_add_executable(apm-gui
  main.cc
)

target_compile_options(apm-gui
  PRIVATE
    -Wall
    -Wextra
    -Wpedantic
)

target_link_libraries(apm-gui
  PRIVATE
    apm_gui_resources
    Qt6::Core
    Qt6::Gui
    Qt6::Qml
    Qt6::Quick
    Qt6::QuickControls2
)

install(TARGETS apm-gui
  RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR}
)

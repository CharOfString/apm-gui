/*
 * Copyright (C) 2026 CharOfString <root@charofstring.cc>
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with this program.  If not, see <https://www.gnu.org/licenses/>.
 * ----------------------------------------------------------------------------
 * Main interface of APM GUI.
 */

import QtQuick
import QtQuick.Controls.Gxde

GXMainWindow {
  id: window

  // 800x600 content area plus shadow/resize margins.
  width: 856
  height: 656
  minimumWidth: 640 + frameMarginLeft + frameMarginRight
  minimumHeight: 480 + frameMarginTop + frameMarginBottom
  visible: true
  title: qsTr("APM GUI")
}

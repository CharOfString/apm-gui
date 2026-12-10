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
 * Entry point for the apm-gui application.
 */

#include <QCoreApplication>
#include <QGuiApplication>
#include <QObject>
#include <QQmlApplicationEngine>
#include <QQuickStyle>
#include <Qt>

int main(int argc, char* argv[]) {
  QGuiApplication app(argc, argv);
  QCoreApplication::setOrganizationName("Amber");
  QCoreApplication::setApplicationName("apm-gui");

  QQuickStyle::setStyle("QtQuick.Controls.Gxde");
  QQuickStyle::setFallbackStyle("Basic");

  QQmlApplicationEngine engine;
  QObject::connect(
      &engine, &QQmlApplicationEngine::objectCreationFailed, &app,
      []() { QCoreApplication::exit(-1); }, Qt::QueuedConnection);

  engine.loadFromModule("Apm.Gui", "MainWindow");

  return QGuiApplication::exec();
}

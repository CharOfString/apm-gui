(* Copyright (C) 2026 CharofString <root@charofstring.cc>
 * This program is free software: you can redistribute it and/or modify it
 * under the terms of the GNU General Public License as published by the Free
 * Software Foundation, either version 3 of the License, or (at your option)
 * any later version.
 *
 * This program is distributed in the hope that it will be useful, but WITHOUT
 * ANY WARRANTY; without even the implied warranty of MERCHANTABILITY or
 * FITNESS FOR A PARTICULAR PURPOSE. See the GNU General Public License for
 * more details.
 *
 * You should have received a copy of the GNU General Public License along
 * with this program. If not, see <https://www.gnu.org/licenses/>.
 * ----------------------------------------------------------------------------
 * Prases the output of APM command apm list --installed.
 * These lines are considered: name/suite[,suite...] version arch [status,...].
 * All other lines are discarded.
 *)

(* Application info struct *)
type app_info = {
  name : string;
  suites : string;  (* A string containing various suites separated by comma *)
  version : string;  (* Installed version, or repo version if not installed *)
  arch : string;
  candidate : string option;
  flags : int;
}

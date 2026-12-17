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

(* Define flags.
 * You may freely bitwise XOR these flags due to how they are defined. e.g.:
 * 1: 000001
 * 2: 000010
 * 1 XOR 2: 000011
 *)
let installed = 1
let automatic = 2
let upgradable = 4
let local = 8
let residual = 16
let unknown = 32

(* Strip ANSI escape code *)
let handle_ansi_escape_code (str_in: string): string =
  let str_len = String.length str_in in
  let buffer_gen = Buffer.create str_len in
  let rec scan_text (cur: int): unit =
    let next_pos = cur + 1 in
    if cur < str_len (* Not end of string *)
    then
      if str_in.[cur] = '\027' && next_pos < str_len && str_in.[next_pos] = '['
      then handle_ansi_char (cur + 2) (* ANSI char hit! Skip '\027' and '[' *)
      else (
        Buffer.add_char buffer_gen str_in.[cur];
        scan_text next_pos
      )
  and handle_ansi_char (cur: int): unit =
    let next_pos = cur + 1 in
    if cur < str_len (* Not end of string *)
    then
      match str_in.[cur] with
      | '@' .. '~' -> scan_text next_pos
      | _ -> handle_ansi_char next_pos
  in scan_text 0;
  Buffer.contents buffer_gen (* Buffer to string *)

(* Validate the string if not empty, and only consists of pure letters,
 * numbers, and (at your opinion) any special character you'd like to have
 *)
let validate_string (whitelisted_chars: char list) (str_in: string): bool =
  let word_list = Utils.char_of_string(str_in) in
  let check_ordinary (char_in: char): bool =
    match char_in with
    | 'a' .. 'z' -> true
    | 'A' .. 'Z' -> true
    | '0' .. '9' -> true
    | _ -> false
  in let check_extras (char_in: char): bool =
    if Utils.is_in_list char_in whitelisted_chars
    then true
    else false
  in let check_helper (char_in: char): bool =
    (check_ordinary char_in) || (check_extras char_in)
  in let rec rec_check (lst: char list): bool =
    match lst with
    | [] -> true
    | head::tail -> (check_helper head) && (rec_check tail)
    | _ -> false
  in (str_in) <> "" && (rec_check word_list)

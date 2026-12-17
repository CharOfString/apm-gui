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
 * Some OCaml utils, call Utils.xxx to use directly.
 *)

(* Folding left for list element *)
let rec fold_left (func: 'b -> 'a -> 'b) (acc: 'b) (lst: 'a list): 'b =
  match lst with
  | [] -> acc
  | cur::remaining_lst -> fold_left func (func acc cur) remaining_lst

(* Folding right for list element *)
let rec fold_right (func: 'a -> 'b -> 'b) (acc: 'b) (lst: 'a list): 'b =
  match lst with
  | [] -> acc
  | cur::remaining_lst -> func cur (fold_right func acc remaining_lst)

(* Convert string to char list *)
let rec char_of_string (str_in: string): char list =
  String.fold_right (fun c acc -> c :: acc) str_in []

(* Checks if an element is in a list *)
let rec is_in_list (target: 'a) (lst: 'a list): bool =
  let check_current (cur: 'a) (remaining: 'a list): bool =
    if cur = target
    then true
    else is_in_list cur remaining
  in match lst with
  | [] -> false
  | head::tail -> check_current head tail
  | _ -> false

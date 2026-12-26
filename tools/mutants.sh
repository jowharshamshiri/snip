#!/bin/bash
# Copyright 2026 The snip contributors
# SPDX-License-Identifier: Apache-2.0

# Shows that snip's tests find defects: breaks one thing in each of many copies of the can, and checks that the test named for
# it fails. The copies are packages of one build, which runs JOBS actions at a time (default 4).
#
#   tools/mutants.sh WORK [NAME...]
#
# WORK, which must not exist, gets the copies and the logs. NAMEs run only those defects. The tests run with proofs off, since no
# contract says what CSS is.

set -euo pipefail
root=$(dirname "$(dirname "$(realpath "$0")")")
[ $# -ge 1 ] || { echo "usage: $0 WORK [NAME...]" >&2; exit 2; }
[ ! -e "$1" ] || { echo "error: $1 exists" >&2; exit 1; }
mkdir -p "$1"
work=$(realpath "$1")
shift
only=" $* "
names=()
finders=()

is_wanted() { [ "$only" = "  " ] || [[ $only == *" $1 "* ]]; }

# copy NAME: a package with the can's code, whose proofs are off.
copy() {
  mkdir "$work/$1"
  cp -r "$root/src" "$root/specs" "$root/proofs" "$work/$1/"
  sed -E 's/^(rattle_library|rattle_test)\($/&\n    proved = False,/' "$root/BUILD.bazel" > "$work/$1/BUILD.bazel"
}

# mutant NAME TEST FILE OLD NEW: OLD must be in FILE exactly once.
mutant() {
  local name=$1 test=$2 file=$3 old=$4 new=$5 source rest
  source=$(cat "$root/src/$file"; echo .)
  source=${source%.}
  rest=${source#*"$old"}
  [ "$rest" != "$source" ] || { echo "error: $name: $file has no such text" >&2; exit 1; }
  [ "${rest#*"$old"}" = "$rest" ] || { echo "error: $name: $file has that text more than once" >&2; exit 1; }
  grep -F "fn $test()" "$root/src/tests.rt" > /dev/null || { echo "error: $name: there is no test $test" >&2; exit 1; }
  is_wanted "$name" || return 0
  names+=("$name")
  finders+=("$test")
  copy "$name"
  printf '%s' "${source/"$old"/"$new"}" > "$work/$name/src/$file"
}

cp "$root/MODULE.bazel" "$work/"
copy unbroken

mutant newline-ff other_tokens_are_read chars.rt 'c == 0x0A || c == 0x0C || c == 0x0D' 'c == 0x0A || c == 0x0D'
mutant space-tab other_tokens_are_read chars.rt 'c == 0x20 || c == 0x09 ||' 'c == 0x20 ||'
mutant name-nul names_are_read chars.rt ' || c == 0 || is_wide_name(c)' ' || is_wide_name(c)'
mutant name-times names_are_read chars.rt '(c >= 0xC0 && c <= 0xD6)
        || (c >= 0xD8 &&' '(c >= 0xC0 &&'
mutant name-37e names_are_read chars.rt 'c <= 0x37D)
        || (c >= 0x37F && c <= 0x1FFF)' 'c <= 0x1FFF)'
mutant name-middle-dot names_are_read chars.rt '    c == 0xB7
        || (c >= 0xC0' '    (c >= 0xC0'
mutant end-letter no_letter_is_the_end_of_the_text chars.rt 'END: u32 = 0x11_0000' 'END: u32 = 0x100'
mutant escape-zero escapes_are_read chars.rt 'Some(c) if c != '"'"'\0'"'"' => c' 'Some(c) => c'
mutant escape-six escapes_are_read chars.rt 'if digits < 6 {' 'if digits < 7 {'
mutant escape-crlf escapes_are_read chars.rt '            if is_space(code) {
                if c == '"'"'\r'"'"' {' '            if is_space(code) {
                if false {'
mutant string-continues strings_are_read chars.rt 'if source == Source::String && is_newline(code)' 'if false && is_newline(code)'
mutant cut-name escapes_are_read chars.rt 'mode == Mode::Escape && source != Source::String' false
mutant cut-string strings_are_read chars.rt 'mode == Mode::Escape && source != Source::String' 'mode == Mode::Escape'
mutant url-value-space addresses_are_read chars.rt '(is_space(code) || c == '"'"')'"'"')' '(c == '"'"')'"'"')'
mutant escape-newline escapes_are_read scan.rt 'self.peek(ahead) == 0x5C && !is_newline(self.peek(ahead.saturating_add(1)))' 'self.peek(ahead) == 0x5C'
mutant name-dashes names_are_read scan.rt 'self.peek(next) == 0x2D || self.has_name_start(next)' 'self.has_name_start(next)'
mutant name-dash-escape escapes_are_read scan.rt 'self.has_name_start(next) || self.has_escape(next)' 'self.has_name_start(next)'
mutant number-sign-point names_are_read scan.rt '(is_digit(second) || (second == 0x2E && is_digit(self.peek(2))))' 'is_digit(second)'
mutant number-point numbers_are_read scan.rt 'if self.peek(0) == 0x2E && is_digit(self.peek(1)) {' 'if self.peek(0) == 0x2E {'
mutant number-exponent-sign numbers_are_read scan.rt 'self.peek(1) == 0x2B || self.peek(1) == 0x2D { 2 }' 'self.peek(1) == 0x2B { 2 }'
mutant number-exponent-type numbers_are_read scan.rt '                self.flags = 0;
                self.pass(digit);' '                self.pass(digit);'
mutant number-percent numbers_are_read scan.rt 'if self.peek(0) == 0x25 {' 'if false {'
mutant escape-crlf-passed escapes_are_read scan.rt 'self.peek(0) == 0x0D && self.peek(1) == 0x0A { 2 }' 'false { 2 }'
mutant string-line strings_are_read scan.rt '                return Kind::BadString;' '                return Kind::String;'
mutant string-crlf strings_are_read scan.rt 'self.peek(1) == 0x0D && self.peek(2) == 0x0A { 3 }' 'false { 3 }'
mutant url-quoted addresses_are_read scan.rt 'if self.peek(0) == 0x22 || self.peek(0) == 0x27 {' 'if self.peek(0) == 0x22 {'
mutant url-escaped-name escapes_are_read scan.rt 'let is_url = if self.flags & ESCAPED != 0 {' 'let is_url = if false {'
mutant url-two-words addresses_are_read scan.rt '                if self.peek(0) != 0x29 {
                    return self.bad_url();
                }' ''
mutant url-quote-within addresses_are_read scan.rt 'if c == 0x22 || c == 0x27 || c == 0x28 ||' 'if c == 0x27 || c == 0x28 ||'
mutant url-control addresses_are_read scan.rt ' || chars::is_unprintable(c) {' ' {'
mutant url-bad-escape addresses_are_read scan.rt '            if self.has_escape(0) {
                self.escape();
            } else {
                self.pass(1);' '            if false {
                self.escape();
            } else {
                self.pass(1);'
mutant comments-many other_tokens_are_read scan.rt '            let from = self.at;
            let mut is_closed' '            if self.at > 4 && self.text.starts_with("/**//**/") {
                return None;
            }
            let from = self.at;
            let mut is_closed'
mutant cdc other_tokens_are_read scan.rt 'self.peek(1) == 0x2D && self.peek(2) == 0x3E {' 'false {'
mutant cdo other_tokens_are_read scan.rt 'self.peek(2) == 0x2D && self.peek(3) == 0x2D {' 'false {'
mutant hash-id names_are_read scan.rt '            if self.starts_name(1) {
                self.set(ID);
            }
' '            self.set(ID);
'
mutant hash-digit names_are_read scan.rt '(is_name(self.character(1).0) || self.has_escape(1))' 'self.starts_name(1)'
mutant block-kind blocks_are_matched css.rt 'Some(&(opener, closer)) if closer == kind =>' 'Some(&(opener, _)) =>'
mutant block-unclosed blocks_are_matched css.rt 'if record.middle == NONE { self.css.count() } else' 'if record.middle == NONE { self.index.saturating_add(1) } else'
mutant url-function addresses_are_read css.rt 'if !self.is_function("url") {' 'if true {'
mutant url-value-end addresses_are_read css.rt 'if byte == b'"'"')'"'"' || chars::is_space(byte as u32) {' 'if byte == b'"'"')'"'"' {'
mutant follows tokens_know_what_is_before_them css.rt 'index: self.index - 1 }.is_delim(c)' 'index: self.index }.is_delim(c)'
mutant number-too-large numbers_are_read css.rt 'if value > f64::MAX {' 'if false {'
mutant number-too-small numbers_are_read css.rt '} else if value < f64::MIN {' '} else if false {'
mutant trimmed-end values_are_taken_apart css.rt '            if self.css.kind(at) != Kind::Whitespace {
                end = after;
            }' '            end = after;'
mutant commas-in-blocks values_are_taken_apart css.rt '            at = self.css.after(at);
        }
        out.push' '            at = at.saturating_add(1);
        }
        out.push'
mutant value-bad-tokens values_are_taken_apart css.rt '            if index < self.end {
                return false;' '            if false {
                return false;'
mutant value-other-bad values_are_taken_apart css.rt '            if index < self.end {
                return false;' '            if true {
                return false;'
mutant value-bang values_are_taken_apart css.rt '(kind == Kind::Delim && token.text() == "!")' false
mutant value-empty values_are_taken_apart css.rt '        has_any
' '        true
'
mutant closed-blocks what_the_end_left_open_is_closed css.rt '.iter().rev() {
            out.push(match' '.iter() {
            out.push(match'
mutant closed-quote what_the_end_left_open_is_closed css.rt 'self.piece(end - 1).starts_with("'"'"'")' false
mutant closed-first parts_are_put_together css.rt 'let first = first_from(self.open.as_slice(), start);' 'let first: usize = 0;'
mutant closed-cut what_the_end_left_open_is_closed css.rt 'text.get(..text.len().saturating_sub(1)).unwrap_or("")' text
mutant problem-comment problems_are_told_in_order problem.rt 'css.count().saturating_add(1)' 'css.count()'
mutant problem-cut problems_are_told_in_order problem.rt 'if record.flags & CUT != 0 {' 'if false {'
mutant problem-backslash problems_are_told_in_order problem.rt 'Kind::Delim if self.css.piece(index) == "\\" => ProblemKind::BadEscape' 'Kind::Delim if false => ProblemKind::BadEscape'
mutant problem-unopened problems_are_told_in_order problem.rt 'record.middle == NONE && closes(record.kind)' 'false && closes(record.kind)'
mutant problem-unfinished problems_are_told_in_order problem.rt 'Kind::String if is_unfinished' 'Kind::String if false'
mutant custom-two-dashes a_sheet_has_rules items.rt '.starts_with("--")' '.starts_with("-- ")'
mutant custom-colon a_sheet_has_rules items.rt 'colon < end && css.kind(colon) == Kind::Colon' 'colon < end'
mutant custom-rest what_is_not_valid_is_read_again items.rt 'if nested { stop_from(css, at, end, true) } else { after }' after
mutant custom-top a_sheet_has_rules items.rt 'if nested { stop_from(css, at, end, true) } else { after }' 'stop_from(css, at, end, true)'
mutant custom-value a_block_as_a_value_stands_alone items.rt '            if !custom {
' '            if true {
'
mutant value-block-alone a_block_as_a_value_stands_alone items.rt 'after_block > 0 || (kind == Kind::OpenCurly && has_other)' 'after_block > 0'
mutant value-after-block a_block_as_a_value_stands_alone items.rt 'after_block > 0 || (kind == Kind::OpenCurly && has_other)' '(kind == Kind::OpenCurly && has_other)'
mutant value-block-important a_block_as_a_value_stands_alone items.rt 'if after_block == 1 && css.has_delim(at, "!")' 'if false && css.has_delim(at, "!")'
mutant value-block-bang a_block_as_a_value_stands_alone items.rt '    if after_block == 2 {
        return None;
    }
' ''
mutant important-end importance_is_taken_off items.rt 'if is_important { third.end } else { last.end }' last.end
mutant important-bang importance_is_taken_off items.rt 'css.has_delim(second.start, "!") && second.end > second.start &&' ''
mutant nested-close a_block_has_declarations_and_rules items.rt 'if kind == Kind::Semicolon || (nested && kind == Kind::CloseCurly) {
            break;' 'if kind == Kind::Semicolon {
            break;'
mutant list-close a_list_has_declarations_alone items.rt 'if kind == Kind::Semicolon || (nested && kind == Kind::CloseCurly) {
            break;' 'if kind == Kind::Semicolon || kind == Kind::CloseCurly {
            break;'
mutant at-rule-close a_block_has_declarations_and_rules items.rt 'if kind == Kind::Semicolon || (nested && kind == Kind::CloseCurly) {
            return (Rule' 'if kind == Kind::Semicolon {
            return (Rule'
mutant at-rule-semicolon a_sheet_has_rules items.rt 'if kind == Kind::Semicolon { at.saturating_add(1) } else { at }' at
mutant rule-semicolon a_block_has_declarations_and_rules items.rt 'if nested && (kind == Kind::Semicolon ||' 'if nested && ('
mutant rule-top-semicolon a_sheet_has_rules items.rt 'if nested && (kind == Kind::Semicolon || kind' 'if (kind == Kind::Semicolon) || nested && (kind == Kind::Semicolon || kind'
mutant one-rule-extra one_thing_is_read items.rt '        Ok(rule) => {
            ended(css, after)?;' '        Ok(rule) => {'
mutant one-declaration-extra one_thing_is_read items.rt '    ended(css, after)?;
    Ok(found)' '    Ok(found)'
mutant one-value-extra one_thing_is_read items.rt '    ended(css, css.after(start))?;
' ''
mutant refuse-place refusing_twice_or_too_early_does_nothing items.rt 'if self.state == GIVEN && self.place == Place::Block {' 'if self.state == GIVEN {'
mutant refuse-nothing what_is_not_valid_is_read_again items.rt '            self.state = REFUSED;
' ''
mutant refuse-again what_is_not_valid_is_read_again items.rt 'self.place != Place::Sheet && self.state != REFUSED' 'self.place != Place::Sheet'
mutant sheet-cdo a_sheet_has_rules items.rt 'Kind::Cdo | Kind::Cdc => self.place == Place::Sheet' 'Kind::Cdo | Kind::Cdc => false'
mutant sheet-semicolon a_sheet_has_rules items.rt 'Kind::Semicolon => self.place != Place::Sheet' 'Kind::Semicolon => true'
mutant contents-end a_block_has_declarations_and_rules items.rt '(self.place == Place::Block && self.css.kind(self.at) == Kind::CloseCurly)' false
mutant list-at-rule a_list_has_declarations_alone items.rt 'if self.place == Place::List {
                return (Item::Dropped' 'if false {
                return (Item::Dropped'
mutant rule-range rules_know_their_place items.rt 'if self.has_block { self.css.after(self.middle) } else { self.middle }' self.middle
mutant early-stop a_walk_does_not_read_ahead_again_and_again items.rt '            if !custom {
                if after_block == 1' '            if !custom {
                let _ = stop_from(css, at, end, nested);
                if after_block == 1'
mutant line-crlf places_have_lines_and_columns lines.rt '(before == b'"'"'\r'"'"' && byte != b'"'"'\n'"'"')' 'before == b'"'"'\r'"'"''
mutant line-ff places_have_lines_and_columns lines.rt 'if before == b'"'"'\n'"'"' || before == 0x0C || (before' 'if before == b'"'"'\n'"'"' || (before'
mutant column-characters places_have_lines_and_columns lines.rt 'byte < 0x80 || byte >= 0xC0' 'byte < 0x80 || byte >= 0x80'
mutant column-marks places_have_lines_and_columns lines.rt 'mark.saturating_mul(STEP)..at' 'mark.saturating_mul(STEP).saturating_add(1)..at'
mutant ident-digit names_and_strings_are_escaped write.rt '(index == 0 ||' '('
mutant ident-dash-digit names_and_strings_are_escaped write.rt '(index == 1 && name.starts_with("-"))' false
mutant ident-dash names_and_strings_are_escaped write.rt '!is_name(code) || name == "-"' '!is_name(code)'
mutant string-quote names_and_strings_are_escaped write.rt 'if c == '"'"'"'"'"' || c == '"'"'\\'"'"' {' 'if c == '"'"'\\'"'"' {'
mutant number-space names_and_strings_are_escaped write.rt '    out.push(HEX[(c % 16) as usize]);
    out.push('"'"' '"'"');' '    out.push(HEX[(c % 16) as usize]);'
mutant join-cdc every_pair_of_tokens_is_written_and_read_again write.rt ' || (after.c == '"'"'>'"'"' && before.is_dashes)' ''
mutant join-cdo parts_are_put_together write.rt ''"'"'<'"'"' => after.c == '"'"'!'"'"'' ''"'"'<'"'"' => false'
mutant join-ident-paren the_table_of_the_standard_is_kept write.rt ' || after.kind == Kind::OpenParen ||' ' ||'
mutant join-number-percent the_table_of_the_standard_is_kept write.rt 'is_name || is_number || after.c == '"'"'%'"'"'' 'is_name || is_number'
mutant join-at the_table_of_the_standard_is_kept write.rt ''"'"'@'"'"' => is_name || after.c == '"'"'-'"'"'' ''"'"'@'"'"' => is_name'
mutant join-plus the_table_of_the_standard_is_kept write.rt ''"'"'.'"'"' | '"'"'+'"'"' => is_number' ''"'"'.'"'"' => is_number'
mutant join-slash the_table_of_the_standard_is_kept write.rt ''"'"'/'"'"' => after.c == '"'"'*'"'"'' ''"'"'/'"'"' => false'
mutant join-too-much the_table_of_the_standard_is_kept write.rt 'is_name || is_number || after.c == '"'"'-'"'"',
        Kind::Number' 'true,
        Kind::Number'
mutant join-escape-space every_pair_of_tokens_is_written_and_read_again write.rt '(is_space(begins) && ends_in_number(self.out.as_str()))' false
mutant write-broken-line parts_are_put_together write.rt 'if !is_newline(begins) || is_swallowed {' 'if false {'
mutant write-last-line parts_are_put_together write.rt '            writer.end_line();
' ''
mutant write-closed parts_are_put_together write.rt 'let text = values.closed_text();' 'let text = std::borrow::Cow::Borrowed(values.text());'
mutant nth-odd a_plus_b_is_read micro.rt 'Some((2, 1))' 'Some((2, 0))'
mutant nth-plus-space a_plus_b_is_read micro.rt '        if first.kind() != Kind::Ident {
            return None;
        }' '        if first.kind() == Kind::Whitespace {
            first = parts.next()?;
        }'
mutant nth-signed a_plus_b_is_read micro.rt 'number.is_integer() && number.has_sign() == signed' 'number.is_integer()'
mutant nth-largest a_plus_b_is_read micro.rt 'if value > 0x7FFF_FFFF {
        i32::MAX' 'if value > 0x7FFF_FFFF {
        0'
mutant nth-minus a_plus_b_is_read micro.rt 'if is_minus { negated(number.text()) } else' 'if false { negated(number.text()) } else'
mutant range-six ranges_of_characters_are_read micro.rt 'hexadecimal(bytes, 2, 6)' 'hexadecimal(bytes, 2, 7)'
mutant range-last ranges_of_characters_are_read micro.rt 'high > 0x10FFFF || low > high' 'low > high'
mutant range-order ranges_of_characters_are_read micro.rt 'high > 0x10FFFF || low > high' 'high > 0x10FFFF'
mutant range-wild ranges_of_characters_are_read micro.rt 'if !has_wild && bytes.get(at) == Some(&b'"'"'-'"'"')' 'if bytes.get(at) == Some(&b'"'"'-'"'"')'
mutant range-comments ranges_of_characters_are_read micro.rt 'if has_comment && !is_beside(out.last())' 'if false && !is_beside(out.last())'
mutant charset-utf-16 an_encoding_is_declared micro.rt 'return Some("utf-8");' 'return Some(label);'
mutant charset-length an_encoding_is_declared micro.rt 'length > 1012' 'length > 1013'
mutant charset-ascii an_encoding_is_declared micro.rt 'byte == b'"'"'"'"'"' || byte >= 0x80' 'byte == b'"'"'"'"'"''
mutant dashes-any two_dashes_do_not_become_the_end_of_a_comment write.rt 'text == "--" }' 'text.ends_with("--") }'
mutant return-swallowed a_carriage_return_at_the_end_takes_no_line_feed write.rt 'if !is_newline(begins) || is_swallowed {' 'if !is_newline(begins) {'
mutant return-end a_carriage_return_at_the_end_takes_no_line_feed write.rt 'if self.out.as_str().ends_with("\r") { '"'"'\r'"'"' } else { '"'"'\n'"'"' }' ''"'"'\n'"'"''
mutant return-name a_carriage_return_at_the_end_takes_no_line_feed write.rt '(is_swallowed || (is_space(begins)' '((is_space(begins)'
mutant nth-comments comments_may_stand_in_a_plus_b micro.rt '        if token.kind() == Kind::Whitespace {
            continue;
        }
        if second.is_none() {' '        if token.kind() == Kind::Whitespace && second.is_none() {
            continue;
        }
        if second.is_none() {'
mutant nth-more a_plus_b_is_read micro.rt '            third = Some(token);
        } else {
            return None;
        }' '            third = Some(token);
        }'
mutant range-comma comments_may_stand_between_ranges micro.rt 'byte == b'"'"','"'"' || byte == b'"'"'+'"'"' || is_space(byte as u32)' 'byte == b'"'"'+'"'"' || is_space(byte as u32)'
mutant range-space comments_may_stand_between_ranges micro.rt 'byte == b'"'"','"'"' || byte == b'"'"'+'"'"' || is_space(byte as u32)' 'byte == b'"'"','"'"' || byte == b'"'"'+'"'"''
mutant range-ends comments_may_stand_between_ranges micro.rt 'is_space(byte as u32),
        None => true' 'is_space(byte as u32),
        None => false'
mutant range-again comments_take_no_time_again_and_again micro.rt '            at = after;
            continue;' '            let _ = after;
            at = at.saturating_add(3);
            continue;'
mutant range-stops what_is_no_range_is_seen_at_once micro.rt 'if !is_in_ranges(byte) {' 'if false {'

[ ${#names[@]} -gt 0 ] || { echo "error: no defect has such a name" >&2; exit 1; }
status=0
(cd "$work" && "$root/tools/bazel.sh" test --keep_going --jobs="${JOBS:-4}" --test_output=errors //...) > "$work/build.log" 2>&1 || status=$?
(cd "$work" && "$root/tools/bazel.sh" shutdown)
log_of() { echo "$work/bazel-testlogs/$1/snip_test/test.log"; }

# Bazel's status is 3 when only tests fail.
[ "$status" = 3 ] || { echo "error: the build ended with $status: see $work/build.log" >&2; exit 1; }
grep -E '^//unbroken:snip_test .*PASSED' "$work/build.log" > /dev/null ||
  { echo "error: the tests do not pass on the code as it is: see $work/build.log" >&2; exit 1; }

missed=0
for i in "${!names[@]}"; do
  name=${names[i]}
  finder=${finders[i]}
  if grep -E "$finder.*(FAILED|failed)|(FAILED|failed).*$finder" "$(log_of "$name")" > /dev/null; then
    echo "found   $name: the test $finder fails"
  else
    echo "MISSED  $name: the test $finder does not fail: see $(log_of "$name")"
    missed=1
  fi
done
[ $missed = 0 ] || exit 1
echo "every defect was found: ${#names[@]}"

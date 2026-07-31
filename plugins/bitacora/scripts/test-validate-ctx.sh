#!/usr/bin/env bash
# Asserts validate-ctx.sh classifies the three golden fixtures correctly.
set -uo pipefail  # no -e: the validator exits non-zero intentionally; we capture $? manually
DIR="$(cd "$(dirname "$0")" && pwd)"
VALIDATOR="$DIR/validate-ctx.sh"
FIXTURES="$DIR/../skills/jira-comment-format/examples"

fail=0
check() {
  local file="$1" expected_word="$2" expected_code="$3" out code
  out="$("$VALIDATOR" "$file" 2>/dev/null)"
  code=$?
  if [[ "$out" == "$expected_word" && "$code" == "$expected_code" ]]; then
    echo "PASS: $(basename "$file") → $out ($code)"
  else
    echo "FAIL: $(basename "$file") → got '$out' ($code), expected '$expected_word' ($expected_code)"
    fail=1
  fi
}

check "$FIXTURES/compliant.txt"                       compliant     0
check "$FIXTURES/compliant-with-preamble.txt"         compliant     0
check "$FIXTURES/malformed.txt"                       malformed     1
check "$FIXTURES/malformed-bare-url.txt"              malformed     1
check "$FIXTURES/malformed-tool-leak.txt"             malformed     1
check "$FIXTURES/malformed-preamble-bare-url.txt"     malformed     1
check "$FIXTURES/malformed-preamble-missing-sections.txt" malformed 1
check "$FIXTURES/non-ctx.txt"                         not-in-format 2
check "$FIXTURES/archive.txt"                         not-in-format 2
check "$FIXTURES/compliant-enriched.txt"              compliant     0
check "$FIXTURES/compliant-core-only.txt"             compliant     0
check "$FIXTURES/malformed-artifacts-bare-url.txt"    malformed     1

# startswith, not substring: a comment mentioning [CTX] mid-line is NOT compliant
mkstdin="$(mktemp)"
trap 'rm -f "$mkstdin"' EXIT
printf 'see the [CTX] note\nStatus: x\nNext: y\n' | "$VALIDATOR" >"$mkstdin" 2>/dev/null; code=$?
if [[ "$(cat "$mkstdin")" == "not-in-format" && "$code" == "2" ]]; then
  echo "PASS: mid-line [CTX] mention → not-in-format (2)"
else
  echo "FAIL: mid-line [CTX] mention → got '$(cat "$mkstdin")' ($code)"
  fail=1
fi

# Positive: a wrapped URL (markdown link) keeps the body compliant
printf '[CTX] Status update\n\nStatus: x\n\nDone:\n\n- PR opened: [#7951](https://github.com/acme/frontend/pull/7951)\n\nNext:\n\n- Merge.\n' \
  | "$VALIDATOR" >"$mkstdin" 2>/dev/null; code=$?
if [[ "$(cat "$mkstdin")" == "compliant" && "$code" == "0" ]]; then
  echo "PASS: wrapped URL [label](url) → compliant (0)"
else
  echo "FAIL: wrapped URL [label](url) → got '$(cat "$mkstdin")' ($code)"
  fail=1
fi

# Positive: autolink form <url> keeps the body compliant
printf '[CTX] Status update\n\nStatus: x\n\nDone:\n\n- PR opened: <https://github.com/acme/frontend/pull/7951>\n\nNext:\n\n- Merge.\n' \
  | "$VALIDATOR" >"$mkstdin" 2>/dev/null; code=$?
if [[ "$(cat "$mkstdin")" == "compliant" && "$code" == "0" ]]; then
  echo "PASS: autolink <url> → compliant (0)"
else
  echo "FAIL: autolink <url> → got '$(cat "$mkstdin")' ($code)"
  fail=1
fi

# CRLF regression: per the file header, CRLF line endings are accepted as content.
# Bash glob `*` matches \r, so "Status:"* matches "Status:\r" without a strip pass.
# Lock that in so a future refactor doesn't break it. (See review 2026-05-28.)
printf '[CTX] x\r\nStatus: y\r\nNext: z\r\n' | "$VALIDATOR" >"$mkstdin" 2>/dev/null; code=$?
if [[ "$(cat "$mkstdin")" == "compliant" && "$code" == "0" ]]; then
  echo "PASS: CRLF-encoded compliant → compliant (0)"
else
  echo "FAIL: CRLF-encoded compliant → got '$(cat "$mkstdin")' ($code)"
  fail=1
fi

printf '[CTX] x\r\nStatus: y\r\n' | "$VALIDATOR" >"$mkstdin" 2>/dev/null; code=$?
if [[ "$(cat "$mkstdin")" == "malformed" && "$code" == "1" ]]; then
  echo "PASS: CRLF + missing Next → malformed (1)"
else
  echo "FAIL: CRLF + missing Next → got '$(cat "$mkstdin")' ($code)"
  fail=1
fi

printf '[CTX] x\r\nStatus: y\r\nNext: z\r\nhttps://bare.example.com\r\n' | "$VALIDATOR" >"$mkstdin" 2>/dev/null; code=$?
if [[ "$(cat "$mkstdin")" == "malformed" && "$code" == "1" ]]; then
  echo "PASS: CRLF + bare URL → malformed (1)"
else
  echo "FAIL: CRLF + bare URL → got '$(cat "$mkstdin")' ($code)"
  fail=1
fi

### lossy-read: a [CTX] whose marker lost its brackets in transit (see issue #138).
# mcp-atlassian's jira_get_issue runs a Jira-wiki-markup pass over ADF plain text,
# so "[CTX] …" arrives as "CTX …". Without this class the body reads as a free-form
# human comment and the corpus silently comes back empty.

expect_stdin() {
  local label="$1" expected_word="$2" expected_code="$3" body="$4" code
  printf '%b' "$body" | "$VALIDATOR" >"$mkstdin" 2>/dev/null; code=$?
  if [[ "$(cat "$mkstdin")" == "$expected_word" && "$code" == "$expected_code" ]]; then
    echo "PASS: $label → $expected_word ($expected_code)"
  else
    echo "FAIL: $label → got '$(cat "$mkstdin")' ($code), expected '$expected_word' ($expected_code)"
    fail=1
  fi
}

# Core signature: bracket-less marker PLUS an intact [CTX] skeleton.
expect_stdin "bracket-stripped marker + skeleton" lossy-read 4 \
  'CTX Session handoff\nStatus: In progress\nNext: open the PR\n'

# Conservatism: a human comment that merely starts with "CTX" and has no skeleton
# is still an ordinary non-[CTX] comment — do not cry lossy-read on it.
expect_stdin "bare CTX mention, no skeleton" not-in-format 2 \
  'CTX is a nice format for status notes.\nJust thinking out loud here.\n'

# Word boundary: "CTX" must be the whole marker token, not a prefix of another word.
expect_stdin "CTXNOTAMARKER prefix + skeleton" not-in-format 2 \
  'CTXNOTAMARKER handoff\nStatus: In progress\nNext: open the PR\n'

# Preamble handling matches the [CTX] path: skip notes, then test the first real line.
expect_stdin "lossy marker behind a preamble" lossy-read 4 \
  '_(Replaces malformed comment 58307.)_\n\nCTX Session handoff\nStatus: In progress\nNext: open the PR\n'

# CRLF bodies must classify identically (same guarantee as the [CTX] path).
expect_stdin "CRLF lossy marker" lossy-read 4 \
  'CTX Session handoff\r\nStatus: In progress\r\nNext: open the PR\r\n'

# Regression: a well-formed [CTX] is untouched by the new class.
expect_stdin "intact marker still compliant" compliant 0 \
  '[CTX] Session handoff\nStatus: In progress\nNext: open the PR\n'

exit $fail

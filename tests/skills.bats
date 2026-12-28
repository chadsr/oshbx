#!/usr/bin/env bash
# shellcheck shell=bats
load 'test_helper'
setup() { common_setup; }

# Fills SKILLS with the directory of each skill, and fails when the folder holds none.
skill_dirs() {
  SKILLS=("$ROOT"/skills/*/)
  ((${#SKILLS[@]})) && [[ -d "${SKILLS[0]}" ]] || fail "$ROOT/skills holds no skill"
}
# The front matter of file $1, from its first line to the next one made of dashes.
front() { awk 'NR == 1 && $0 == "---" {on = 1; next} on && $0 == "---" {exit} on' "$1"; }

@test "skills: A skill for each job (The two skills): skills/ holds oshbx-config and oshbx-plugin" {
  run ls "$ROOT/skills"
  assert_success
  assert_line 'oshbx-config'
  assert_line 'oshbx-plugin'
}

@test "skills: The front matter of a skill (The front matter): name equals the directory of the skill, and its description mentions oshbx" {
  local skill dir name description
  skill_dirs
  for skill in "${SKILLS[@]}"; do
    dir="${skill%/}"
    name="$(front "$skill/SKILL.md" | sed -n 's/^name: *//p')"
    assert_equal "${dir##*/}" "$name"
    description="$(front "$skill/SKILL.md" | sed -n 's/^description: *//p')"
    assert_matches "$description" 'oshbx'
    ((${#description} >= 40)) || fail "the description of $skill is shorter than 40 characters"
  done
}

@test "skills: A skill works on its own (One file): the directory of each skill holds SKILL.md alone" {
  local skill
  skill_dirs
  for skill in "${SKILLS[@]}"; do assert_equal 'SKILL.md' "$(ls -A "$skill")"; done
}

@test "skills: A skill works on its own (No way to the guide): no skill says docs/ or github.io" {
  local skill
  skill_dirs
  for skill in "${SKILLS[@]}"; do
    run grep -nE 'docs/|github\.io' "$skill/SKILL.md"
    [[ "$status" == 1 ]] || fail "grep gave status $status on $skill/SKILL.md: $output"
  done
}

@test "skills: A skill keeps to 200 lines (The count): each SKILL.md runs to 200 lines at most" {
  local skill lines
  skill_dirs
  for skill in "${SKILLS[@]}"; do
    lines="$(wc -l <"$skill/SKILL.md")" || fail "cannot count the lines of $skill/SKILL.md"
    ((lines <= 200)) || fail "$skill/SKILL.md has $lines lines"
  done
}

@test "skills: The example of the plugin skill (The wants of the example): oshbx plugins wants accepts the plugin the skill shows, with status 0" {
  local block first name description
  block="$(awk '$0 == "```conf" {on = 1; next} on && $0 == "```" {exit} on' "$ROOT/skills/oshbx-plugin/SKILL.md")"
  first="${block%%$'\n'*}"
  [[ "$first" =~ ^#\ .*/plugins/([a-z0-9-]+)/plugin\.conf$ ]] ||
    fail "the example doesn't begin with the path of its plugin.conf"
  name="${BASH_REMATCH[1]}"
  description="$(sed -n 's/^description //p' <<<"$block")"
  printf '%s\n' "$block" | write_conf "$name"
  run oshbx "$BATS_TEST_TMPDIR" plugins wants "$name"
  assert_success
  assert_line -n 0 "$name: $description"
}

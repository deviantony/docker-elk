#!/usr/bin/env bash

set -eu
set -o pipefail

repo_root="$(cd "${BASH_SOURCE[0]%/*}/../../.." && pwd)"
source "${repo_root}/setup/lib.sh"

capture_file="$(mktemp)"
trap 'rm -f "$capture_file"' EXIT

function curl {
	local prev=''
	local arg
	for arg in "$@"; do
		if [[ "$prev" == '-d' ]]; then
			printf '%s' "$arg" >"$capture_file"
		fi
		prev="$arg"
	done
	printf '200'
}

function assert_eq {
	local expected=$1
	local actual=$2
	local label=$3
	if [[ "$expected" != "$actual" ]]; then
		echo "FAIL [${label}]: expected '${expected}', got '${actual}'" >&2
		exit 1
	fi
}

# Passwords with quotes, backslashes, and JSON escape sequences must round-trip cleanly.
declare -a test_passwords=(
	'simple'
	'pa"ss\word'
	'literal\nsequence\t"quoted"'
	$'with\ttab\nand\rcr'
	'inject","roles":["superuser"],"x":"'
)

for pw in "${test_passwords[@]}"; do
	: >"$capture_file"
	set_user_password 'logstash_internal' "$pw"
	actual_pw="$(jq -er '.password' "$capture_file")"
	assert_eq "$pw" "$actual_pw" "set_user_password"

	: >"$capture_file"
	create_user 'logstash_internal' "$pw" 'logstash_writer'
	actual_pw="$(jq -er '.password' "$capture_file")"
	actual_role="$(jq -er '.roles[0]' "$capture_file")"
	actual_role_count="$(jq -er '.roles | length' "$capture_file")"
	assert_eq "$pw" "$actual_pw" "create_user password"
	assert_eq 'logstash_writer' "$actual_role" "create_user role"
	assert_eq '1' "$actual_role_count" "create_user role count"
done

echo 'PASS: setup/lib.sh JSON escaping tests'

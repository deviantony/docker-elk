#!/usr/bin/env bash

set -eu
set -o pipefail

repo_root="$(cd "${BASH_SOURCE[0]%/*}/../../.." && pwd)"
source "${repo_root}/setup/lib.sh"

declare mock_response=''

function curl {
	printf '%s' "$mock_response"
}

stdout_file="$(mktemp)"
stderr_file="$(mktemp)"
trap 'rm -f "$stdout_file" "$stderr_file"' EXIT

# 200 -> exists (1) on stdout, nothing on stderr
mock_response=$'HTTP/1.1 200 OK\r\n\r\n{"logstash_internal":{}}200'
check_user_exists 'logstash_internal' >"$stdout_file" 2>"$stderr_file"
[[ "$(cat "$stdout_file")" == '1' ]] || { echo "FAIL [200]: unexpected stdout '$(cat "$stdout_file")'" >&2; exit 1; }
[[ -z "$(cat "$stderr_file")" ]] || { echo "FAIL [200]: unexpected stderr '$(cat "$stderr_file")'" >&2; exit 1; }

# 404 -> does not exist (0) on stdout, nothing on stderr
mock_response=$'HTTP/1.1 404 Not Found\r\n\r\n{}404'
check_user_exists 'logstash_internal' >"$stdout_file" 2>"$stderr_file"
[[ "$(cat "$stdout_file")" == '0' ]] || { echo "FAIL [404]: unexpected stdout '$(cat "$stdout_file")'" >&2; exit 1; }
[[ -z "$(cat "$stderr_file")" ]] || { echo "FAIL [404]: unexpected stderr '$(cat "$stderr_file")'" >&2; exit 1; }

# 401 -> non-zero exit, HTTP error response on stderr (not stdout) so command substitution in entrypoint.sh does not swallow it
mock_response=$'HTTP/1.1 401 Unauthorized\r\n\r\n{"error":"unauthorized"}401'
declare -i rc=0
check_user_exists 'logstash_internal' >"$stdout_file" 2>"$stderr_file" || rc=$?
if (( rc == 0 )); then
	echo 'FAIL [401]: expected non-zero exit code' >&2
	exit 1
fi
if [[ -n "$(cat "$stdout_file")" ]]; then
	echo "FAIL [401]: expected empty stdout, got '$(cat "$stdout_file")'" >&2
	exit 1
fi
if [[ "$(cat "$stderr_file")" != *'401 Unauthorized'* ]]; then
	echo "FAIL [401]: expected HTTP error on stderr, got '$(cat "$stderr_file")'" >&2
	exit 1
fi

echo 'PASS: setup/lib.sh check_user_exists tests'

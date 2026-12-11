#!/usr/bin/env bash

set -eu
set -o pipefail

repo_root="$(cd "${BASH_SOURCE[0]%/*}/../../.." && pwd)"
source "${repo_root}/setup/lib.sh"

attempt_file="$(mktemp)"
trap 'rm -f "$attempt_file"' EXIT

function sleep { :; }
function seq {
	echo 1
	echo 2
}

# Case 1: wait_for_elasticsearch — attempt 1 fails with curl exit 7, attempt 2 gets HTTP 401 (curl exit 0).
# Result must reflect the final attempt (1), not the stale curl exit code (7).
echo 0 >"$attempt_file"
function curl {
	local n
	n=$(( $(cat "$attempt_file") + 1 ))
	echo "$n" >"$attempt_file"
	if (( n == 1 )); then
		printf '000'
		return 7
	fi
	printf 'HTTP/1.1 401 Unauthorized\r\n\r\n{"error":"unauthorized"}401'
	return 0
}

declare -i rc=0
wait_for_elasticsearch >/dev/null || rc=$?
if (( rc != 1 )); then
	echo "FAIL [wait_for_elasticsearch stale exit code]: expected 1, got ${rc}" >&2
	exit 1
fi

# Case 2: wait_for_elasticsearch — final attempt still fails with curl exit 7 -> returns 7.
function curl {
	printf '000'
	return 7
}

rc=0
wait_for_elasticsearch >/dev/null || rc=$?
if (( rc != 7 )); then
	echo "FAIL [wait_for_elasticsearch final curl error]: expected 7, got ${rc}" >&2
	exit 1
fi

# Case 3: wait_for_builtin_users — attempt 1 fails with curl exit 7, attempt 2 gets HTTP 401 (curl exit 0).
# Result must reflect the final attempt (1), not the stale curl exit code (7).
echo 0 >"$attempt_file"
function curl {
	local n
	n=$(( $(cat "$attempt_file") + 1 ))
	echo "$n" >"$attempt_file"
	if (( n == 1 )); then
		return 7
	fi
	printf 'HTTP/1.1 401 Unauthorized\r\n\r\n{"error":"unauthorized"}\n'
	return 0
}

rc=0
wait_for_builtin_users >/dev/null || rc=$?
if (( rc != 1 )); then
	echo "FAIL [wait_for_builtin_users stale exit code]: expected 1, got ${rc}" >&2
	exit 1
fi

# Case 4: wait_for_builtin_users — attempt 1 fails with curl exit 7, attempt 2 returns >1 reserved users -> returns 0.
echo 0 >"$attempt_file"
function curl {
	local n
	n=$(( $(cat "$attempt_file") + 1 ))
	echo "$n" >"$attempt_file"
	if (( n == 1 )); then
		return 7
	fi
	printf '  "_reserved" : true,\n  "_reserved" : true,\n'
	return 0
}

rc=0
wait_for_builtin_users >/dev/null || rc=$?
if (( rc != 0 )); then
	echo "FAIL [wait_for_builtin_users recovery]: expected 0, got ${rc}" >&2
	exit 1
fi

echo 'PASS: setup/lib.sh wait retry exit code tests'

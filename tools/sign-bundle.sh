#!/usr/bin/env bash
#
# Signs an app bundle using a configured local signing identity when available
# in the keychain, falling back to ad-hoc signing (`-`) when the identity is
# absent (e.g., on CI runners or fresh clones).
#
# Usage:
#   tools/sign-bundle.sh <bundle-path> [identity]
#
# Environment overrides:
#   CODESIGN           codesign executable (default: codesign)
#   CODESIGN_IDENTITY  signing identity name, 40-hex SHA-1, or '-' for ad-hoc
#                      (default: CopyQmac Local Code Signing)
#   SECURITY           security executable (default: security)

set -euo pipefail

bundle="${1:-}"
if [ -z "${bundle}" ] || [ ! -d "${bundle}" ]; then
    echo "error: bundle directory not found at '${bundle}'" >&2
    exit 1
fi

codesign_bin="${CODESIGN:-codesign}"
security_bin="${SECURITY:-security}"
if [ "$#" -ge 2 ]; then
    identity="$2"
else
    identity="${CODESIGN_IDENTITY-CopyQmac Local Code Signing}"
fi

if [ -z "${identity}" ] || [ "${identity}" = "-" ]; then
    "${codesign_bin}" --force --sign - "${bundle}"
    echo "Signed ${bundle} (ad-hoc)"
    exit 0
fi

# Query matching code-signing identities without `-v`, because local self-signed
# certificates carry CSSMERR_TP_NOT_TRUSTED until explicitly trusted yet produce
# valid signatures with a stable leaf-certificate designated requirement.
identity_output="$("${security_bin}" find-identity -p codesigning 2>/dev/null || true)"

resolved_sha1="$(
    printf '%s\n' "${identity_output}" | awk -v target="${identity}" '
        /^[[:space:]]*Matching identities[[:space:]]*$/ { in_matching = 1; next }
        /^[[:space:]]*Valid identities only[[:space:]]*$/ { in_matching = 0; next }
        !in_matching { next }
        {
            line = $0
            sub(/^[[:space:]]*[0-9]+\)[[:space:]]*/, "", line)
            if (!match(line, /^[0-9A-Fa-f]{40}[[:space:]]+".*"([[:space:]]+\([^)]*\))?[[:space:]]*$/)) {
                next
            }
            sha1 = substr(line, 1, 40)
            tail = substr(line, 41)
            sub(/^[[:space:]]*"/, "", tail)

            suffix = ""
            if (sub(/"[[:space:]]*$/, "", tail)) {
                cn = tail
            } else if (match(tail, /"[[:space:]]+\([^)]*\)[[:space:]]*$/)) {
                cn = substr(tail, 1, RSTART - 1)
                suffix = substr(tail, RSTART + 1)
                sub(/^[[:space:]]+/, "", suffix)
                sub(/[[:space:]]+$/, "", suffix)
            } else {
                next
            }

            if (suffix != "" && suffix != "(CSSMERR_TP_NOT_TRUSTED)") {
                next
            }

            matched = 0
            if (target ~ /^[0-9A-Fa-f]{40}$/) {
                if (tolower(sha1) == tolower(target)) matched = 1
            } else if (cn == target) {
                matched = 1
            }

            if (matched) {
                if (suffix == "") {
                    trusted_sha1 = sha1
                    exit
                }
                if (untrusted_sha1 == "") {
                    untrusted_sha1 = sha1
                }
            }
        }
        END {
            if (trusted_sha1 != "") {
                print trusted_sha1
            } else if (untrusted_sha1 != "") {
                print untrusted_sha1
            }
        }
    '
)"

if [ -n "${resolved_sha1}" ]; then
    "${codesign_bin}" --force --sign "${resolved_sha1}" "${bundle}"
    echo "Signed ${bundle} with local identity \"${identity}\" (${resolved_sha1})"
else
    echo "Signing identity \"${identity}\" not found in keychain; falling back to ad-hoc signature"
    "${codesign_bin}" --force --sign - "${bundle}"
    echo "Signed ${bundle} (ad-hoc)"
fi

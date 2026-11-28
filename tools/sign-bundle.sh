#!/usr/bin/env bash
#
# Signs an app bundle with the local code-signing identity, or ad-hoc (`-`).
#
# Usage:
#   tools/sign-bundle.sh <bundle-path> <identity>
#
# The identity argument is required and is the only source of the name: the
# script never invents one. Without CODESIGN_IDENTITY_REQUIRED=1 it falls back
# to ad-hoc signing when no certificate of that name is installed, which keeps
# fresh clones and CI runners working. A certificate that is installed under
# that name but unusable (expired or rejected) stops the build, as does an
# identity marked required with CODESIGN_IDENTITY_REQUIRED=1 that cannot be
# used: the script never silently produces an ad-hoc signature that drops the
# Accessibility grant. Pass `-` to sign ad hoc explicitly.
#
# Environment overrides:
#   CODESIGN                     codesign executable (default: codesign)
#   SECURITY                     security executable (default: security)
#   CODESIGN_IDENTITY_REQUIRED   fail instead of falling back to ad-hoc (default: 0)

set -euo pipefail

bundle="${1:-}"
if [ -z "${bundle}" ] || [ ! -d "${bundle}" ]; then
    echo "error: bundle directory not found at '${bundle}'" >&2
    exit 1
fi

codesign_bin="${CODESIGN:-codesign}"
security_bin="${SECURITY:-security}"
identity="${2:-}"
identity_required="${CODESIGN_IDENTITY_REQUIRED:-0}"

if [ "${identity}" = "-" ]; then
    "${codesign_bin}" --force --sign - "${bundle}"
    echo "Signed ${bundle} (ad-hoc)"
    exit 0
fi

if [ -z "${identity}" ]; then
    echo "error: a signing identity name is required and cannot be empty (pass '-' for ad-hoc signing)" >&2
    exit 1
fi

# Query matching code-signing identities without `-v`, because local self-signed
# certificates carry CSSMERR_TP_NOT_TRUSTED until explicitly trusted yet produce
# valid signatures with a stable leaf-certificate designated requirement.
if ! identity_output="$("${security_bin}" find-identity -p codesigning 2>/dev/null)"; then
    echo "error: '${security_bin} find-identity -p codesigning' failed, so signing identity \"${identity}\" cannot be resolved" >&2
    exit 1
fi

resolution="$(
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

            if (tolower(cn) != tolower(target)) {
                next
            }

            saw_match = 1
            if (suffix == "") {
                trusted_sha1 = sha1
                exit
            }
            if (suffix == "(CSSMERR_TP_NOT_TRUSTED)" && untrusted_sha1 == "") {
                untrusted_sha1 = sha1
            }
        }
        END {
            if (trusted_sha1 != "") {
                print "sha1=" trusted_sha1
            } else if (untrusted_sha1 != "") {
                print "sha1=" untrusted_sha1
            }
            print "matched=" (saw_match ? 1 : 0)
        }
    '
)"

resolved_sha1="$(printf '%s\n' "${resolution}" | sed -n 's/^sha1=//p')"
identity_seen="$(printf '%s\n' "${resolution}" | sed -n 's/^matched=//p')"

if [ -n "${resolved_sha1}" ]; then
    "${codesign_bin}" --force --sign "${resolved_sha1}" "${bundle}"
    echo "Signed ${bundle} with local identity \"${identity}\" (${resolved_sha1})"
    exit 0
fi

if [ "${identity_required}" = "1" ] || [ "${identity_seen}" = "1" ]; then
    echo "error: signing identity \"${identity}\" is not usable (not installed, expired, or rejected); refusing to sign ad-hoc and drop the Accessibility grant" >&2
    exit 1
fi

echo "Signing identity \"${identity}\" not found in keychain; falling back to ad-hoc, which loses the Accessibility grant on the next reinstall"
"${codesign_bin}" --force --sign - "${bundle}"
echo "Signed ${bundle} (ad-hoc)"

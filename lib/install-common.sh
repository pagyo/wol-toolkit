#!/bin/sh
# Shared installation detection/removal helpers for WOL Toolkit.

LEGACY_V1_0_SHA256="fd91718dc84b6de06350869e020d5f9c0ea32a10ae6d15d6b6968cc082edf7d1"
LEGACY_V1_1_SHA256="7a90608a2cab0dde930ec9c0840f51f0265882da8a9f67a5a09f35932b16aa97"
LEGACY_V1_2_SHA256="3844a5aa6503d225931829c47ece7eb125f0b28f1858aee02687b5a1d1600bfc"
LEGACY_V1_3_SHA256="a18d52a366723eaff300f33bc4e9a6aa8e7cdf901b9fdf8a538ced9fbd7b409d"

##
# Calculates a SHA-256 digest using the first supported hashing tool.
#
# Parameters:
#   $1  File to hash.
# Output:
#   Writes the lowercase/implementation-provided hexadecimal digest.
# Returns:
#   0 on success; 1 when no supported SHA-256 tool is available.
#
calculate_sha256()
{
    calculate_sha256_file="$1"

    if command -v sha256sum >/dev/null 2>&1; then
        sha256sum "$calculate_sha256_file" | awk '{ print $1 }'
        return
    fi

    if command -v openssl >/dev/null 2>&1; then
        openssl dgst -sha256 "$calculate_sha256_file" | awk '{ print $NF }'
        return
    fi

    return 1
}

##
# Identifies an original v1.0-v1.3 installation by its exact historical hash.
#
# Parameters:
#   $1  Legacy wol executable to identify.
# Output:
#   Writes the matching legacy version number.
# Returns:
#   0 for a known original file; 1 for modified/unknown files or hashing failure.
#
identify_legacy_version()
{
    identify_legacy_file="$1"
    identify_legacy_hash=$(calculate_sha256 "$identify_legacy_file") || return 1

    case "$identify_legacy_hash" in
        "$LEGACY_V1_0_SHA256") printf '%s\n' "1.0" ;;
        "$LEGACY_V1_1_SHA256") printf '%s\n' "1.1" ;;
        "$LEGACY_V1_2_SHA256") printf '%s\n' "1.2" ;;
        "$LEGACY_V1_3_SHA256") printf '%s\n' "1.3" ;;
        *) return 1 ;;
    esac
}

##
# Reads one non-empty metadata value without requiring an external cat command.
#
# Parameters:
#   $1  Metadata file path.
# Output:
#   Writes the first metadata line.
# Returns:
#   0 for a readable non-empty value; 1 otherwise.
#
read_metadata_file()
{
    read_metadata_path="$1"
    read_metadata_value=""

    [ -r "$read_metadata_path" ] || return 1
    IFS= read -r read_metadata_value < "$read_metadata_path" || [ -n "$read_metadata_value" ] || return 1
    [ -n "$read_metadata_value" ] || return 1
    printf '%s\n' "$read_metadata_value"
}

##
# Validates the numeric dotted version syntax accepted by installation compatibility code.
#
# Parameters:
#   $1  Version string.
# Returns:
#   0 for a valid dotted numeric version; 1 otherwise.
#
is_valid_version()
{
    is_valid_version_value="$1"

    case "$is_valid_version_value" in
        ""|.*|*.|*..*|*[!0-9.]*)
            return 1
            ;;
        *)
            return 0
            ;;
    esac
}

##
# Validates the eight-digit RELEASE identifier.
#
# Parameters:
#   $1  Release string.
# Returns:
#   0 when the value contains exactly eight digits; 1 otherwise.
#
is_valid_release()
{
    is_valid_release_value="$1"

    [ "${#is_valid_release_value}" -eq 8 ] || return 1
    case "$is_valid_release_value" in
        *[!0-9]*) return 1 ;;
        *) return 0 ;;
    esac
}

##
# Verifies that an installed tree has the expected current WOL Toolkit ownership markers.
#
# Globals:
#   APP_DIR, COMMAND_LINK
# Returns:
#   0 only when required files and the exact relative command symlink are present.
#
is_current_installation_structure()
{
    [ -f "$APP_DIR/bin/wol.sh" ] || return 1
    [ -f "$APP_DIR/lib/wol.awk" ] || return 1
    [ -f "$APP_DIR/lib/network.awk" ] || return 1
    [ -L "$COMMAND_LINK" ] || return 1
    [ "$(readlink "$COMMAND_LINK")" = "../share/wol-toolkit/bin/wol.sh" ] || return 1
}

##
# Classifies the existing installation without modifying it.
#
# Globals:
#   APP_DIR, COMMAND_LINK; sets WOL_INSTALLED_KIND, WOL_INSTALLED_VERSION and WOL_INSTALLED_RELEASE.
# Returns:
#   0. Detection result is returned through the WOL_INSTALLED_* globals.
#
detect_installed_wol()
{
    WOL_INSTALLED_KIND="none"
    WOL_INSTALLED_VERSION=""
    WOL_INSTALLED_RELEASE=""

    if [ -d "$APP_DIR" ] || [ -e "$APP_DIR/VERSION" ] || [ -e "$APP_DIR/RELEASE" ]; then
        WOL_INSTALLED_VERSION=$(read_metadata_file "$APP_DIR/VERSION") || {
            WOL_INSTALLED_KIND="unknown"
            return
        }
        WOL_INSTALLED_RELEASE=$(read_metadata_file "$APP_DIR/RELEASE") || {
            WOL_INSTALLED_KIND="unknown"
            return
        }
        is_valid_version "$WOL_INSTALLED_VERSION" || {
            WOL_INSTALLED_KIND="unknown"
            return
        }
        is_valid_release "$WOL_INSTALLED_RELEASE" || {
            WOL_INSTALLED_KIND="unknown"
            return
        }
        is_current_installation_structure || {
            WOL_INSTALLED_KIND="unknown"
            return
        }
        WOL_INSTALLED_KIND="current"
        return
    fi

    if [ -e "$COMMAND_LINK" ] || [ -L "$COMMAND_LINK" ]; then
        if [ -f "$COMMAND_LINK" ] && [ ! -L "$COMMAND_LINK" ]; then
            WOL_INSTALLED_VERSION=$(identify_legacy_version "$COMMAND_LINK") || {
                WOL_INSTALLED_KIND="unknown"
                return
            }
            WOL_INSTALLED_KIND="legacy"
            return
        fi

        WOL_INSTALLED_KIND="unknown"
    fi
}

##
# Compares dotted numeric versions component by component.
#
# Parameters:
#   $1  Left version.
#   $2  Right version.
# Output:
#   Writes -1, 0 or 1.
# Returns:
#   0 when AWK completes successfully.
#
compare_versions()
{
    compare_versions_left="$1"
    compare_versions_right="$2"

    awk -v left="$compare_versions_left" -v right="$compare_versions_right" '
        BEGIN {
            left_count = split(left, left_part, ".")
            right_count = split(right, right_part, ".")
            count = (left_count > right_count ? left_count : right_count)

            for (i = 1; i <= count; i++) {
                left_value = (i <= left_count ? left_part[i] + 0 : 0)
                right_value = (i <= right_count ? right_part[i] + 0 : 0)
                if (left_value < right_value) { print -1; exit }
                if (left_value > right_value) { print 1; exit }
            }
            print 0
        }
    '
}

##
# Checks whether the detected current installation must be protected from downgrade/reinstall.
#
# Globals:
#   WOL_INSTALLED_VERSION, WOL_INSTALLED_RELEASE, TARGET_VERSION, TARGET_RELEASE
# Returns:
#   0 if installed is newer, or same VERSION with same/newer RELEASE; 1 otherwise.
#
installed_is_same_or_newer()
{
    installed_compare=$(compare_versions "$WOL_INSTALLED_VERSION" "$TARGET_VERSION")

    [ "$installed_compare" -gt 0 ] && return 0
    [ "$installed_compare" -lt 0 ] && return 1

    awk -v installed="$WOL_INSTALLED_RELEASE" -v target="$TARGET_RELEASE" \
        'BEGIN { exit !((installed + 0) >= (target + 0)) }'
}

##
# Removes only an installation previously classified as safely owned by WOL Toolkit.
#
# Globals:
#   WOL_INSTALLED_KIND, WOL_INSTALLED_VERSION, WOL_INSTALLED_RELEASE, APP_DIR, COMMAND_LINK, COMPLETION_FILE
# Output:
#   Writes a description of the removal.
# Returns:
#   0 for current/legacy/none; 1 for unknown installation state.
#
remove_detected_wol()
{
    case "$WOL_INSTALLED_KIND" in
        current)
            printf 'WOL Toolkit v%s r%s eltavolitasa...\n' \
                "$WOL_INSTALLED_VERSION" "$WOL_INSTALLED_RELEASE"
            rm -f "$COMMAND_LINK" "$COMPLETION_FILE"
            rm -rf "$APP_DIR"
            ;;
        legacy)
            printf 'WOL Toolkit v%s (legacy) eltavolitasa...\n' "$WOL_INSTALLED_VERSION"
            rm -f "$COMMAND_LINK" "$COMPLETION_FILE"
            ;;
        none)
            return 0
            ;;
        *)
            return 1
            ;;
    esac
}

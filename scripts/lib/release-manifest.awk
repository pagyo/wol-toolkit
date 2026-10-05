# Parse and validate WOL Toolkit release manifests.
#
# Usage:
#   awk -v mode=validate -f scripts/lib/release-manifest.awk FILE
#   awk -v mode=get -v key=VERSION -f scripts/lib/release-manifest.awk FILE
#
# The manifest is data, never shell code. Values intentionally use a restricted
# character set so consumers do not need shell evaluation or escaping.

BEGIN {
    required["VERSION"] = 1
    required["RELEASE"] = 1
    required["TAG"] = 1
    required["COMMIT"] = 1
    required["TYPE"] = 1
    required["ARCHIVE"] = 1
    required["SHA256"] = 1
    error = 0
}

/^[[:space:]]*$/ { next }

{
    separator = index($0, "=")
    if (separator <= 1) {
        fail("invalid line " NR)
        next
    }

    manifest_key = substr($0, 1, separator - 1)
    manifest_value = substr($0, separator + 1)

    if (!(manifest_key in required)) {
        fail("unknown key: " manifest_key)
        next
    }
    if (seen[manifest_key]++) {
        fail("duplicate key: " manifest_key)
        next
    }
    if (manifest_value == "") {
        fail("empty value: " manifest_key)
        next
    }

    value[manifest_key] = manifest_value
}

END {
    for (manifest_key in required) {
        if (!(manifest_key in value))
            fail("missing key: " manifest_key)
    }

    if (!error)
        validate_values()

    if (error)
        exit 1

    if (mode == "" || mode == "validate")
        exit 0

    if (mode == "get") {
        if (!(key in required)) {
            print "release-manifest: unknown requested key: " key > "/dev/stderr"
            exit 1
        }
        print value[key]
        exit 0
    }

    print "release-manifest: unsupported mode: " mode > "/dev/stderr"
    exit 1
}

function validate_values(    expected_tag, expected_archive) {
    if (value["VERSION"] !~ /^[0-9]+\.[0-9]+\.[0-9]+(-rc[1-9][0-9]*)?$/)
        fail("invalid VERSION")

    if (value["RELEASE"] !~ /^[0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]$/)
        fail("invalid RELEASE")

    if (value["TYPE"] != "rc" && value["TYPE"] != "final")
        fail("invalid TYPE")

    if (value["COMMIT"] !~ /^[0-9a-f][0-9a-f]*$/ || (length(value["COMMIT"]) != 40 && length(value["COMMIT"]) != 64))
        fail("invalid COMMIT")

    if (value["SHA256"] !~ /^[0-9a-f][0-9a-f]*$/ || length(value["SHA256"]) != 64)
        fail("invalid SHA256")

    expected_tag = "v" value["VERSION"]
    if (value["TAG"] != expected_tag)
        fail("TAG does not match VERSION")

    expected_archive = "wol-toolkit-" value["VERSION"] "-r" value["RELEASE"] ".tar.gz"
    if (value["ARCHIVE"] != expected_archive)
        fail("ARCHIVE does not match VERSION and RELEASE")

    if (value["TYPE"] == "rc" && value["VERSION"] !~ /-rc[1-9][0-9]*$/)
        fail("TYPE rc requires an RC VERSION")

    if (value["TYPE"] == "final" && value["VERSION"] ~ /-rc[1-9][0-9]*$/)
        fail("TYPE final requires a final VERSION")
}

function fail(message) {
    print "release-manifest: " message > "/dev/stderr"
    error = 1
}

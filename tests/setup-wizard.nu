use ../scripts/setup-wizard.nu [STEPS resolve-steps validate-gopass-mode]

def assert-eq [actual expected label: string] {
    if $actual != $expected {
        error make { msg: $"($label): expected ($expected | to nuon), got ($actual | to nuon)" }
    }
}

def assert-err [block: closure label: string] {
    let failed = (try { do $block; false } catch { true })
    if not $failed {
        error make { msg: $"($label): expected an error, but succeeded" }
    }
}

# 1. Step 1 is always secrets (gopass / fnox / age).
assert-eq ($STEPS | first | get id) "secrets" "first step is secrets"

# 2. Default resolves all steps in canonical order.
assert-eq (resolve-steps) ["secrets", "packages", "tools", "dotfiles", "apps", "sync"] "default all steps"

# 3. --only preserves canonical order (secrets always runs before tools/sync even if passed last).
assert-eq (resolve-steps "sync,tools,secrets") ["secrets", "tools", "sync"] "--only canonical order"

# 4. --skip removes specified steps.
assert-eq (resolve-steps "" "packages,apps") ["secrets", "tools", "dotfiles", "sync"] "--skip steps"

# 5. Combining --only and --skip.
assert-eq (resolve-steps "secrets,tools,dotfiles" "tools") ["secrets", "dotfiles"] "--only + --skip"

# 6. Unknown step errors cleanly.
assert-err { resolve-steps "secrets,bogus" } "unknown step in --only"
assert-err { resolve-steps "" "bogus" } "unknown step in --skip"

# 7. gopass mode validation.
assert-eq (validate-gopass-mode "JOIN") "join" "valid gopass mode normalized"
assert-err { validate-gopass-mode "invalid" } "invalid gopass mode"

print "setup-wizard step resolution, ordering, and flag validation passed"

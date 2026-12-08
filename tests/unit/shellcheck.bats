#!/usr/bin/env bats
# Static analysis: shellcheck must pass on every shell file in the repo.

load test_helper

@test "shellcheck: ozo-virt-install.sh" {
    run shellcheck -x "${REPO_ROOT}/ozo-virt-install.sh"
    assert_success
}

@test "shellcheck: ozo-rpmbuild.sh" {
    run shellcheck "${REPO_ROOT}/ozo-rpmbuild.sh"
    assert_success
}

@test "shellcheck: the test helpers and integration scripts" {
    run shellcheck -s bash "${REPO_ROOT}/tests/unit/test_helper.bash" "${REPO_ROOT}/tests/integration/package-test.sh"
    assert_success
}

@test "shellcheck: the example configuration parses as shell" {
    run shellcheck -s bash -e SC2034 "${REPO_ROOT}/ozo-virt-install-guest-example.conf"
    assert_success
}

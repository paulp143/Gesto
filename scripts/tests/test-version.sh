#!/bin/bash
# Tests for scripts/release/version.sh (issue #128).
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

version_sh="$scripts_dir/release/version.sh"

# A repository with three commits and the tag v1.2.3 on the third one.
repo="$TEST_TMP/repo"
git init -q "$repo"
for i in 1 2 3; do
    git -C "$repo" -c user.email=t@example.invalid -c user.name=t -c commit.gpgsign=false \
        commit -q --allow-empty -m "commit $i"
done
git -C "$repo" tag v1.2.3

cd "$repo" || exit 1

# The tag is on HEAD: prints version and commit count.
assert_exit 0 "$version_sh" v1.2.3
assert_output_contains "marketing_version=1.2.3"
assert_output_contains "build_number=3"

# Invalid tags and a missing argument are usage errors.
for bad in 1.2.3 v1.2 v01.2.3 v1.2.3-beta; do
    assert_exit 2 "$version_sh" "$bad"
done
assert_exit 2 "$version_sh"

# A tag that does not exist.
assert_exit 1 "$version_sh" v9.9.9
assert_output_contains "not found"

# HEAD moved on after the tag: the build would not match the tag.
git -c user.email=t@example.invalid -c user.name=t -c commit.gpgsign=false \
    commit -q --allow-empty -m "commit 4"
assert_exit 1 "$version_sh" v1.2.3
assert_output_contains "HEAD is not"

# A shallow clone cannot give a reliable commit count.
git clone -q --depth 1 "file://$repo" "$TEST_TMP/shallow"
cd "$TEST_TMP/shallow" || exit 1
git tag v1.0.0
assert_exit 3 "$version_sh" v1.0.0
assert_output_contains "shallow"

cd "$scripts_dir" || exit 1
finish

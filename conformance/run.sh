#!/bin/bash
# Copyright 2026 The snip contributors
# SPDX-License-Identifier: Apache-2.0

# Runs snip on the cases that this folder holds, after checking that they are the files SHA256SUMS pins, and times it on texts that make work
# grow. It fails if a file differs, a case gives another result, or a time grows too fast.

set -euo pipefail
cd "$(dirname "$(realpath "$0")")"
sha256sum --check --strict --quiet SHA256SUMS
../tools/bazel.sh build //:conformance
bazel-bin/conformance cases
bazel-bin/conformance times

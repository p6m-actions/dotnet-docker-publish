#!/usr/bin/env bash
# Compose the image reference p6m-actions/dotnet-docker-publish builds, tags and reports:
#
#   REGISTRY/IMAGE-NAME:IMAGE-TAG     when a registry is given
#   IMAGE-NAME:IMAGE-TAG              when it isn't
#
# Inputs arrive as environment variables, never interpolated into the script:
#
#   INPUT_IMAGE_NAME   required
#   INPUT_IMAGE_TAG    default "latest"
#   INPUT_REGISTRY     optional; a trailing "/" is dropped
#
# Writes `image-uri` to $GITHUB_OUTPUT. action.yml hands that one value to docker/build-push-action
# as the tag and to the caller as the `image-uri` output, so the two can't disagree. A reference
# Docker would refuse is refused here, by name, before anything is built. The specification is
# docs/design/image-reference.md.
set -euo pipefail

name="${INPUT_IMAGE_NAME:-}"
tag="${INPUT_IMAGE_TAG:-latest}"
registry="${INPUT_REGISTRY:-}"
registry="${registry%/}"
output="${GITHUB_OUTPUT:-/dev/null}"

fail() { echo "Error: $*" >&2; exit 1; }

[ -n "$name" ] || fail "image-name is required."

# Docker's reference grammar: a repository path is lowercase components of [a-z0-9] joined by
# '.', '_', '__' or '-', separated by '/'; a tag is up to 128 of [A-Za-z0-9_.-], not starting
# with '.' or '-'. The registry host may carry a port.
path_re="^[a-z0-9]+(([._]|__|-+)[a-z0-9]+)*(/[a-z0-9]+(([._]|__|-+)[a-z0-9]+)*)*$"
[[ "$name" =~ $path_re ]] ||
  fail "image-name '$name' isn't a valid repository name: use lowercase letters, digits, and '.', '_' or '-' between them, with '/' between path components."
[[ "$tag" =~ ^[A-Za-z0-9_][A-Za-z0-9_.-]{0,127}$ ]] ||
  fail "image-tag '$tag' isn't a valid tag: use up to 128 letters, digits, '_', '.' or '-', not starting with '.' or '-'."
if [ -n "$registry" ]; then
  [[ "$registry" =~ ^[a-z0-9]([a-z0-9.-]*[a-z0-9])?(:[0-9]+)?(/[a-z0-9]+(([._]|__|-+)[a-z0-9]+)*)*$ ]] ||
    fail "registry '$registry' isn't a valid registry: use a lowercase host, an optional :port, and optional lowercase path components."
fi

if [ -n "$registry" ]; then
  ref="$registry/$name:$tag"
else
  ref="$name:$tag"
fi

echo "image-uri=$ref" >> "$output"
echo "Image reference: $ref"

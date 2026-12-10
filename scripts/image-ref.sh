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
hub=""

[ -n "$name" ] || fail "image-name is required."

# Docker's reference grammar (distribution/reference): a repository path is lowercase components
# of [a-z0-9] joined by '.', '_', '__' or '-', separated by '/'. It may start with a registry
# domain: a host of components of [A-Za-z0-9] with inner '-', joined by '.', or a bracketed IPv6
# address, with an optional :port. Docker reads the first path part as a domain when it holds a '.'
# or ':', is "localhost", starts with '[', or holds an uppercase letter (a path can't). A tag is up
# to 128 of [A-Za-z0-9_.-], not starting with '.' or '-'.
comp="[a-z0-9]+(([._]|__|-+)[a-z0-9]+)*"
path_re="^$comp(/$comp)*$"
label="([A-Za-z0-9]|[A-Za-z0-9][A-Za-z0-9-]*[A-Za-z0-9])"
ipv6="\[[A-Fa-f0-9:]+\]"
domain_re="^($label(\.$label)*|$ipv6)(:[0-9]+)?$"

# Whether Docker would read a reference's first path part as its registry domain.
is_domain() { [[ "$1" == *.* || "$1" == *:* || "$1" == localhost || "$1" == \[* || "$1" =~ [A-Z] ]]; }

if [ -n "$registry" ]; then
  # The registry carries the domain, so the name is a path alone.
  [[ "$name" =~ $path_re ]] ||
    fail "image-name '$name' isn't a valid repository name: use lowercase letters, digits, and '.', '_' or '-' between them, with '/' between path components."
  host="${registry%%/*}"
  rest=""
  [[ "$registry" == */* ]] && rest="${registry#*/}"
  [[ "$host" =~ $domain_re ]] && { [ -z "$rest" ] || [[ "$rest" =~ $path_re ]]; } ||
    fail "registry '$registry' isn't a valid registry: use a host (letters, digits, '-' and '.', or a bracketed IPv6 address), an optional :port, and optional lowercase path components."
  path="${rest:+$rest/}$name"
  hub="$host"
else
  # Without a registry, the name may carry its own: localhost:5000/app, MyHost/app, [::1]:5000/app.
  first="${name%%/*}"
  if [[ "$name" == */* ]] && is_domain "$first"; then
    [[ "$first" =~ $domain_re && "${name#*/}" =~ $path_re ]] ||
      fail "image-name '$name' isn't a valid reference: use a registry host with an optional :port, then lowercase path components."
    path="${name#*/}"
    hub="$first"
  else
    [[ "$name" =~ $path_re ]] ||
      fail "image-name '$name' isn't a valid repository name: use lowercase letters, digits, and '.', '_' or '-' between them, with '/' between path components."
    # Docker Hub's reading: a one-part name is an official image, under library/.
    path="$name"
    [[ "$name" == */* ]] || path="library/$name"
  fi
fi
# Docker Hub, by either name, reads a one-part path as an official image, under library/.
case "$hub" in docker.io | index.docker.io) [[ "$path" == */* ]] || path="library/$path" ;; esac
# Docker caps the repository path, everything after the registry host, at 255 characters
# (distribution/reference NameTotalLengthMax). The host doesn't count.
[ "${#path}" -le 255 ] ||
  fail "image-name '$name' gives a repository path of ${#path} characters ('${path:0:24}...'); Docker allows at most 255 after the registry host."
[[ "$tag" =~ ^[A-Za-z0-9_][A-Za-z0-9_.-]{0,127}$ ]] ||
  fail "image-tag '$tag' isn't a valid tag: use up to 128 letters, digits, '_', '.' or '-', not starting with '.' or '-'."

if [ -n "$registry" ]; then
  ref="$registry/$name:$tag"
else
  ref="$name:$tag"
fi

echo "image-uri=$ref" >> "$output"
echo "Image reference: $ref"

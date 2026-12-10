# Image reference

This document specifies the image reference `dotnet-docker-publish` builds and reports: how it's
composed from the inputs, which references it refuses, and how the action uses it. The logic is
`scripts/image-ref.sh`.

Each normative statement carries a `<!-- claim: id -->` anchor, proven by the proofs in
`proofs/image_ref.prova.lua`. The proofs run the script directly and read `action.yml` for the
wiring.

The build itself is delegated and not proven here: `docker/setup-buildx-action` and
`docker/build-push-action` build the image, push it, and produce the `image-digest` and
`image-metadata` outputs. What these proofs pin down is the reference those actions are handed,
and that the action reports the same one.

## Composition

<!-- claim: with-registry -->
With a `registry`, the reference is `REGISTRY/IMAGE-NAME:IMAGE-TAG`. A trailing `/` on the
registry is dropped, so `ghcr.io/acme/` and `ghcr.io/acme` give the same reference.

<!-- claim: without-registry -->
Without a `registry`, the reference is `IMAGE-NAME:IMAGE-TAG`.

<!-- claim: default-tag -->
Without an `image-tag`, the tag is `latest`.

## Refusals

The action refuses a reference that Docker would refuse, before anything is built, and names the
input that's wrong.

<!-- claim: name-required -->
An empty `image-name` fails the step.

<!-- claim: accepts-docker-references -->
Every reference Docker accepts is accepted. Without a `registry`, an `image-name` may start with its
own registry, as Docker reads one: a first path part that holds a `.` or `:`, is `localhost`, starts
with `[`, or holds an uppercase letter, such as `localhost:5000/app`, `MyHost/app` or
`[::1]:5000/app`. A registry host may use uppercase letters or be a bracketed IPv6 address, as
Docker's grammar allows; only the repository path must be lowercase.

<!-- claim: refuses-invalid-names -->
A repository path in `image-name` or `registry` that isn't lowercase letters and digits, with `.`, `_` or `-`
between them and `/` between path components, fails the step. So does an `image-tag` that isn't up
to 128 letters, digits, `_`, `.` or `-`, or that starts with `.` or `-`. An input that carries a
space, a quote or `$(...)` is refused as a name, never run as shell code.

<!-- claim: path-length -->
A repository path longer than 255 characters fails the step, as Docker refuses it. The path is
everything after the registry host: the `registry` input's own path components and `image-name`,
or `image-name` after its registry. The host and the tag don't count. Without a registry, or with
Docker Hub's host (`docker.io` or `index.docker.io`, in `registry` or at the start of
`image-name`), Docker reads a one-part name as an official image under `library/`, so `app` counts
as `library/app`, and a one-part name may be at most 247 characters.

## One reference, used twice

<!-- claim: one-reference -->
`action.yml` composes the reference in a step with the `id` `ref`, before the build. The build's
`tags` and the `image-uri` output both read `steps.ref.outputs.image-uri`, so the image is pushed
under exactly the reference the action reports.

Before this rule, the `image-uri` output read `steps.build.outputs.image-uri`, which no step
writes, so it was always empty. The build composed its tag separately, in an expression.

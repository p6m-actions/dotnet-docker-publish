# Dotnet Docker Publish

![Latest Release](https://img.shields.io/github/v/release/p6m-actions/dotnet-docker-publish?style=flat-square&label=Latest%20Release&color=blue)

## Description

A GitHub Action that builds and publishes .NET applications as Docker containers. This action simplifies the process of containerizing .NET applications and pushing them to container registries.

## Usage

```yaml
- name: Build and publish Docker image
  uses: p6m-actions/dotnet-docker-publish@v1
  with:
    image-name: my-dotnet-app
    image-tag: ${{ github.sha }}
    registry: ghcr.io
    push: true
```

## Inputs

| Input | Description | Required | Default |
|-------|-------------|----------|---------|
| `dockerfile-path` | Path to the Dockerfile | No | `Dockerfile` |
| `context-path` | Build context path | No | `.` |
| `image-name` | Docker image name | Yes | - |
| `image-tag` | Docker image tag | No | `latest` |
| `registry` | Container registry URL | No | - |
| `push` | Whether to push the image to registry | No | `true` |
| `build-args` | Build arguments for Docker build (multiline string) | No | - |
| `platforms` | Target platforms for multi-platform build | No | `linux/amd64` |

The action checks the reference before it builds anything, and accepts what Docker accepts:

- A repository path, in `image-name` or after the host in `registry`, is lowercase letters and
  digits, with `.`, `_` or `-` between them and `/` between path components.
- The whole repository path, everything after the registry host, is at most 255 characters. A
  one-part name without a registry, or under `docker.io` or `index.docker.io`, counts as
  `library/NAME`, as Docker Hub reads it.
- A registry host is letters (either case), digits, `-` and `.`, or a bracketed IPv6 address, with
  an optional `:port`.
- Without a `registry`, `image-name` may start with its own host, as Docker reads one: a first part
  that holds a `.` or `:`, is `localhost`, starts with `[`, or holds an uppercase letter, such as
  `localhost:5000/app` or `MyHost/app`.
- An `image-tag` is up to 128 letters, digits, `_`, `.` or `-`, not starting with `.` or `-`.

Anything else fails the step with an error that names the input.

## Outputs

| Output | Description |
|--------|-------------|
| `image-digest` | The digest of the built image |
| `image-metadata` | Build result metadata |
| `image-uri` | The reference the image was built and tagged as: `REGISTRY/IMAGE-NAME:IMAGE-TAG`, or `IMAGE-NAME:IMAGE-TAG` without a registry |

## Examples

### Basic Usage

```yaml
- name: Build and publish to Docker Hub
  uses: p6m-actions/dotnet-docker-publish@v1
  with:
    image-name: myapp
    image-tag: v1.0.0
```

### With Registry

```yaml
- name: Build and publish to GitHub Container Registry
  uses: p6m-actions/dotnet-docker-publish@v1
  with:
    image-name: myapp
    image-tag: ${{ github.sha }}
    registry: ghcr.io/${{ github.repository_owner }}
```

### With Build Arguments

```yaml
- name: Build with custom build args
  uses: p6m-actions/dotnet-docker-publish@v1
  with:
    image-name: myapp
    image-tag: latest
    build-args: |
      DOTNET_VERSION=8.0
      BUILD_CONFIGURATION=Release
```

### Multi-platform Build

```yaml
- name: Build for multiple platforms
  uses: p6m-actions/dotnet-docker-publish@v1
  with:
    image-name: myapp
    image-tag: latest
    platforms: linux/amd64,linux/arm64
```

### Complete Workflow Example

```yaml
name: Build and Deploy

on:
  push:
    branches: [main]

jobs:
  build-and-publish:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v5
      
      - name: Login to Container Registry
        uses: p6m-actions/docker-repository-login@v1
        with:
          registry: ghcr.io
          username: ${{ github.actor }}
          password: ${{ secrets.GITHUB_TOKEN }}
      
      - name: Build and publish Docker image
        uses: p6m-actions/dotnet-docker-publish@v1
        with:
          image-name: myapp
          image-tag: ${{ github.sha }}
          registry: ghcr.io/${{ github.repository_owner }}
          dockerfile-path: ./src/MyApp/Dockerfile
          context-path: ./src
```

## Design

The image reference the action builds and reports is specified in
[Image reference](docs/design/image-reference.md). Where this README and the design document
disagree, the design document is the specification.

## Development

The action composes its image reference in `scripts/image-ref.sh`, and hands it to
`docker/build-push-action`, which builds and pushes. The proofs in `proofs/` run the script and read
`action.yml` with [Prova](https://github.com/prova-rs/prova), so nothing is built or pushed.

Each normative statement in the design document carries a `<!-- claim: id -->` anchor, and each
proof names the claims it proves with `covers`. The design documents are declared as Prova's spec
source in `.prova/prova.toml`, which links the documents, the claims, and the proofs into one chain.

From the repository root, use the following commands:

- Run the proofs: `prova`
- List claims that no proof covers: `prova owed`
- List proofs that no claim backs: `prova specs backfill`

When you change the action's behavior, update the design document first, then the proof that
covers the claim, then the script. The `Proofs` workflow runs the proofs on every pull request.

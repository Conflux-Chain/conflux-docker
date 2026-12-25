# How To Build

## Publish a release (recommended)

The `publish image from conflux-rust release` GitHub Action builds a linux/amd64 + linux/arm64 image from the binaries attached to a [conflux-rust release](https://github.com/Conflux-Chain/conflux-rust/releases) and pushes it to DockerHub. It never compiles from source, so the image always contains exactly the released binaries.

1. Make sure the release has both Linux archives:
   - `conflux-vX.Y.Z-linux-x86_64-glibc2.27.tar.gz`
   - `conflux-vX.Y.Z-linux-aarch64-glibc2.27.tar.gz`
2. In the Actions tab, run the workflow with the release tag, or use the CLI. Set `dry_run` to build without pushing:

   ```sh
   gh workflow run publish.yml -R Conflux-Chain/conflux-docker -f version=v3.2.0 -f dry_run=true
   ```

| Release tag | Image tags |
|---|---|
| `v3.2.0` | `3.2.0`, `3.2.0-mainnet` |
| `v3.2.0-testnet` | `3.2.0-testnet` |

Running it again for the same version overwrites these tags. Do this if the binaries of a release are replaced.

To try the build locally: `scripts/fetch-release.sh v3.2.0`, then `docker build -f Dockerfile.release -t conflux-test .`

### Fullstate image

The fullstate image is built by hand:

1. Run `make download-binary TAG=3.2.0` to get the config files of the release. This empties `conflux-binary/` first.
2. Replace `conflux-binary/run/conflux` with the fullstate binary.
3. Build, push and check:

```sh
docker buildx create --name conflux-builder --driver docker-container # only once
docker buildx build --builder conflux-builder -f production/Dockerfile --platform linux/amd64 --provenance=false --sbom=false \
  --output type=image,name=docker.io/confluxchain/conflux-rust:3.2.0-fullstate,push=true,oci-mediatypes=true,compression=gzip,force-compression=true .
scripts/verify-image.sh confluxchain/conflux-rust:3.2.0-fullstate linux/amd64
```

Do not use `docker build` + `docker push` (`make push`, `make push-release`) to publish. When Docker uses the containerd image store, the default for new installations since Docker 29, the pushed image can mix Docker and OCI layer types, and skopeo and buildah cannot pull it. `scripts/verify-image.sh` detects this.

## Dev Image

Dev Image is used to run a Conflux local node, with default config 10 test account wich 1000 CFX, can be auto setup.

1. Download binary from Github release page: `make download-binary TAG=2.0.2`
2. Build image: `make build TAG=2.0.2`
3. Push to DockerHub: `make push TAG=2.0.2`

## Mainnet

1. Download binary from Github release page: `make download-binary TAG=2.0.2`
2. Build image: `make build-release TAG=2.0.2-mainnet`
3. Push to DockerHub: `make push-release TAG=2.0.2-mainnet`

## Testnet

1. Download binary from Github release page: `make download-binary TAG=2.0.2-testnet`
2. Build image: `make build-release TAG=2.0.2-testnet`
3. Push to DockerHub: `make push-release TAG=2.0.2-testnet`

## Buildx

To create images for linux/arm64 and linux/amd64 platforms using Docker buildx, if you see the error `ERROR: Multi-platform build not supported for docker driver`., you can run `docker buildx create --name multiarch --bootstrap --use`.

1. test build(build result will only remain in the build cache): `make buildx TAG=2.4.0-testnet`
2. build local images(build image and load to docker) : `make buildx-load TAG=2.4.0-testnet`
3. build multi-platform images and push to dockerHub: `make buildx-push TAG=2.4.0-testnet`

## Buildx for dev node

dev node should use the mainnet tag to build

1. test build: `make buildx-dev TAG=2.3.5`
2. build local images(build image and load to docker): `make buildx-dev-load TAG=2.3.5`
3. build multi-platform images and push to dockerHub: `make buildx-dev-push TAG=2.3.5`
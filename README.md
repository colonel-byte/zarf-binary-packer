# `PKGNAME`

<!-- TEMPLATE: one paragraph - what this package deploys, which upstream it tracks, and who it is for. -->

## Build

```sh
zarf package create --confirm . --flavor upstream
```

Published automatically on every push to `main` as `oci://ghcr.io/colonel-byte/zarf/PKGNAME`, signed with the org cosign key. A `v*` tag publishes an additional stable tag.

## Deploy

```sh
zarf package deploy oci://ghcr.io/colonel-byte/zarf/PKGNAME \
  --key https://raw.githubusercontent.com/colonel-byte/.github/refs/heads/main/cosign.pub \
  --confirm
```

<!-- TEMPLATE: the variables an operator sets, with an example per deployment scenario. -->

## What it needs off the cluster

<!-- TEMPLATE: external reachability, DNS, credentials - everything the package assumes exists outside the cluster. "Nothing" is a fine answer; say it. -->

## Check before you deploy

<!-- TEMPLATE: the preconditions worth verifying, each as a runnable command where possible. -->

## Gotchas

<!-- TEMPLATE: the surprises - ordering constraints, upgrade caveats, defaults that bite. -->

## Layout

| Path                   | What lives there                                                        |
| ---------------------- | ----------------------------------------------------------------------- |
| `zarf.yaml`            | The package: metadata, images component, chart component                |
| `common/zarf.yaml`     | The chart itself, as an importable `ZarfComponentConfig`                |
| `values/`              | Helm values: `base.yml` shared, one file per flavor                     |
| `.github/hack/zarf.sh` | Regenerates the images list from `zarf dev find-images` on renovate PRs |

# `packer`

A Zarf package that carries [HashiCorp Packer](https://github.com/hashicorp/packer) and a set of its plugins across an air gap and installs them into `~/.cache/packer` on the machine that runs `zarf package deploy`. It needs no cluster. It tracks the upstream releases (`releases.hashicorp.com`, and GitHub releases for plugins outside the `hashicorp` org) and is for anyone who builds machine images where `packer init` cannot reach the internet.

| Component | Binary                         | Version | Installed to                                           |
| --------- | ------------------------------ | ------- | ------------------------------------------------------ |
| `packer`  | `packer`                       | 1.16.3  | `~/.cache/packer/bin/packer`                           |
| `amazon`  | `github.com/hashicorp/amazon`  | 1.8.4   | `~/.cache/packer/plugins/github.com/hashicorp/amazon`  |
| `ansible` | `github.com/hashicorp/ansible` | 1.1.6   | `~/.cache/packer/plugins/github.com/hashicorp/ansible` |
| `qemu`    | `github.com/hashicorp/qemu`    | 1.1.8   | `~/.cache/packer/plugins/github.com/hashicorp/qemu`    |
| `vsphere` | `github.com/vmware/vsphere`    | 2.5.1   | `~/.cache/packer/plugins/github.com/vmware/vsphere`    |

The `packer` component is always deployed. Every plugin is an optional component: it is in the package, but only lands on disk when it is named at deploy time.

## Build

```sh
zarf package create --confirm . --architecture amd64
```

Published automatically on every push to `main` as `oci://ghcr.io/colonel-byte/zarf/packer` for `amd64` and `arm64`, signed with the org cosign key. A `v*` tag publishes an additional stable tag.

## Use it in an air-gapped environment

**1. On a connected machine, pull the package to a file.** Pull the architecture of the machine that will run packer, not of the machine doing the pull.

```sh
zarf package pull oci://ghcr.io/colonel-byte/zarf/packer:<tag> \
  --architecture amd64 \
  --key https://raw.githubusercontent.com/colonel-byte/.github/refs/heads/main/cosign.pub
```

**2. Carry `zarf-package-packer-amd64-*.tar.zst`, the `zarf` binary and [`cosign.pub`](cosign.pub) across the air gap.**

**3. On the air-gapped machine, deploy as the user who will run packer, naming the plugins needed.** `~` resolves to the home of whoever runs the deploy, so do not use `sudo`.

```sh
zarf package deploy zarf-package-packer-amd64-*.tar.zst --key cosign.pub \
  --components amazon,vsphere --confirm
```

Without `--components`, `--confirm` installs packer alone; leave `--confirm` off to be asked about each plugin instead. Another plugin can be added later by deploying again with its name.

**4. Point packer at the binaries.** Add this to the shell profile (or the CI job's environment):

```sh
export PATH="$HOME/.cache/packer/bin:$PATH"
export PACKER_PLUGIN_PATH="$HOME/.cache/packer/plugins"
export CHECKPOINT_DISABLE=1
```

- `PATH` makes `packer` the packaged binary. Skip it to keep a packer that is already installed; the plugins do not depend on it.
- `PACKER_PLUGIN_PATH` is the part that matters: it replaces packer's default plugin directory (`~/.config/packer/plugins`), so packer loads plugins from the package and nowhere else.
- `CHECKPOINT_DISABLE=1` stops packer's version check from calling out to HashiCorp, which only times out behind an air gap.

**5. Use packer as usual.** Keep the `required_plugins` block in the templates - `packer init` finds the plugins already installed and downloads nothing, as long as the version constraints admit the versions in the table above.

```hcl
packer {
  required_plugins {
    amazon = {
      version = "~> 1.8"
      source  = "github.com/hashicorp/amazon"
    }
  }
}
```

```sh
packer plugins installed   # lists the deployed plugins under ~/.cache/packer/plugins
packer init .              # exits 0 without touching the network
packer build .
```

## fapolicyd

On a host that runs `fapolicyd` (the default on STIG-hardened RHEL and its derivatives), nothing in this package will execute until an administrator trusts it: fapolicyd only allows binaries it knows from the RPM database or its trust files, and `~/.cache/packer` is neither. The symptom is `packer: Operation not permitted`, or packer starting and then failing to launch a plugin. This needs root, so it is a request to whoever administers the host rather than a step the packer user can take - hand them this section.

**1. Deploy the package first**, as the packer user. fapolicyd blocks execution, not writing, so the deploy itself succeeds.

**2. As root, trust the deployed files.** Use the real path - `~` here would be root's home.

```sh
fapolicyd-cli --file add /home/<user>/.cache/packer/ --trust-file packer
fapolicyd-cli --update
```

This records the path, size and SHA-256 of every file under the directory in `/etc/fapolicyd/trust.d/packer` and reloads the daemon. Trust is by hash, so the user owning the directory cannot swap a binary for another one and have it run.

**3. Check it.**

```sh
fapolicyd-cli --dump-db | grep .cache/packer   # as root: one line per trusted file
packer plugins installed                       # as the packer user: no "Operation not permitted"
```

Things to know:

- **Every deploy needs the trust refreshed.** A new packer or plugin version, or a plugin component added later, is a new file or a new hash. After deploying, root runs `fapolicyd-cli --file update /home/<user>/.cache/packer/ --trust-file packer && fapolicyd-cli --update`.
- **Trust is per path, so per user.** Each user who deploys the package needs their own directory trusted.
- **`noexec` is a separate control.** If `/home` is mounted `noexec`, as some hardening baselines require, no fapolicyd change helps - the binaries have to live on a filesystem that allows execution.
- **To see what was denied**, look for fanotify events in the audit log: `ausearch -m fanotify -ts recent`.
- A path-based `allow` rule in `/etc/fapolicyd/rules.d/` would also work, but it lets anything written to that user-owned directory run, which defeats the point of fapolicyd. Prefer the trust file.

## What it needs off the cluster

Nothing at deploy time - no cluster, no registry, no network. At create time it needs `releases.hashicorp.com` and `github.com`.

## Check before you deploy

- The package architecture matches the machine: `uname -m` (`x86_64` -> `amd64`, `aarch64` -> `arm64`).
- The machine is Linux; the component is skipped on any other OS.

## Gotchas

- Packer ignores a plugin binary that has no `<binary>_SHA256SUM` file beside it. The deploy writes those; a plugin copied in by hand needs `packer plugins install --path <binary> github.com/<org>/<name>` instead.
- A template that requires a plugin that was not deployed, or whose `required_plugins` constraint excludes the packaged version, makes `packer init` try to download, and fail. Loosen the constraint or bump the pin here.
- Upgrading the package adds the new plugin versions beside the old ones; packer picks the newest that satisfies the constraint. Delete `~/.cache/packer/plugins` before deploying for a clean slate.
- `zarf package remove` does not delete the files. Remove `~/.cache/packer` by hand.
- The vSphere plugin's source address is `github.com/vmware/vsphere`. A template still asking for `github.com/hashicorp/vsphere` will not find it - change the `source`.
- A pin outside the `hashicorp` org must be a GitHub repository named `<org>/packer-plugin-<name>` whose releases carry a `_SHA256SUMS` file and `_linux_<arch>.zip` assets.

## Add or bump a plugin

Edit the pins in [`zarf.yaml`](zarf.yaml) - `metadata.version` for packer, `x-artifacts.plugins` for the plugins, keyed `<org>/<name>` as in the plugin's source address, each with its `# renovate:` comment - then regenerate the components list (needs `yq`, `curl`, `unzip`):

```sh
./.github/hack/zarf.sh
```

Renovate bumps the pins and runs the script on its own PRs. Update the table at the top of this file by hand.

## Layout

| Path                   | What lives there                                                 |
| ---------------------- | ---------------------------------------------------------------- |
| `zarf.yaml`            | The package: the version pins, and the generated components list |
| `.github/hack/zarf.sh` | Regenerates the components list in `zarf.yaml` from the pins     |

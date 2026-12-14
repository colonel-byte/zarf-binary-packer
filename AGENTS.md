# Working in this repository

This package installs HashiCorp Packer and a pinned set of its plugins into `~/.cache/packer` on the machine that runs `zarf package deploy`, so packer works behind an air gap. There is no cluster, chart or image in it - only `files` and a deploy action per plugin. The model to hold: the pins are hand-edited, the `components` list in `zarf.yaml` is generated from them, and the on-disk layout is dictated by packer's plugin loader, not by taste.

## How the package fits together

- [`zarf.yaml`](zarf.yaml) holds the pins - `metadata.version` is the packer release, `x-artifacts.plugins` maps a plugin, keyed `<org>/<name>` as in its `github.com/<org>/<name>` source address, to its version (`hashicorp/*` is fetched from `releases.hashicorp.com`, any other org from the GitHub releases of `<org>/packer-plugin-<name>`) - and the generated `components` list: a required `packer` component and one optional component per plugin, named after the plugin, each written twice - once per architecture, kept or dropped by `selector.architecture` at create time. A deploy only installs the plugins passed to `--components`.
- **Do not hand-edit the `components` list.** [`.github/hack/zarf.sh`](.github/hack/zarf.sh) regenerates it from the pins on every renovate PR. Each entry's checksum and plugin file name (it embeds the plugin API version, e.g. `_x5.0_`) only exist inside the release zip, which is why the script downloads every zip. To add a plugin, add a pin and run the script.
- Every pin carries a `# renovate: datasource=... depName=...` comment on the line above it - that comment is what lets renovate move the pin. A pin without one never updates.
- Packer only loads a plugin from `<PACKER_PLUGIN_PATH>/github.com/<org>/<name>/packer-plugin-<name>_v<version>_x<api>_<os>_<arch>` and only if a `<binary>_SHA256SUM` file holding the binary's hex digest sits beside it. The `destination` paths and each plugin's `onDeploy` action (it writes the digest the script computed) exist to satisfy that; changing either breaks plugin discovery without any error from zarf.
- Build and lint locally with `zarf package create --confirm .` and `zarf dev lint .`. To test a deploy without touching the real home directory, run it with `HOME` pointed at a scratch directory, then follow the README's packer steps against it.
- The versions table in [`README.md`](README.md) is hand-maintained; update it with the pins.

# Markdown line formatting

## Do not hard-wrap lines in Markdown documents

Markdown files should NOT have hard-wrapped or truncated lines. Instead, write full paragraphs and list items on single, continuous lines without manual line breaks, letting editors and renderers handle line wrapping dynamically.

- Write entire paragraphs or list items on a single line without manual line breaks / hard wraps.
- Let editors and rendering tools handle line wrapping dynamically.

## Pad table cells so the columns line up

Tables are written in their aligned form, so that the source reads as a table and a reviewer can see the columns without rendering the file. Pad every cell with spaces to the width of the widest cell in its column, keep one space of padding inside each pipe, and run the dashes of the delimiter row out to that same width. Every line of the table then has the same length.

Write this:

```markdown
| Path                                   | What it holds     |
| -------------------------------------- | ----------------- |
| `.spec.config.registries[N].auth.user` | Registry username |
```

Not this:

```markdown
| Path | What it holds |
| --- | --- |
| `.spec.config.registries[N].auth.user` | Registry username |
```

Adding a row that is wider than the column repads the whole table, which is expected - the alignment is part of the content, not a one-time cleanup.

## Writing style

Use `-` (hyphen), not `—` (em dash), wherever a hyphen reads fine.

# Git

## Commit messages

Keep commit messages to a short title only - no body paragraph explaining the change. End with a `Co-Authored-By` trailer.

```
chore(resources): updated resources files

Co-Authored-By: Claude Sonnet 5 <noreply@anthropic.com>
```

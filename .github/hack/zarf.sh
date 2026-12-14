#!/usr/bin/env bash
# Regenerates the components list in zarf.yaml from the pins: metadata.version (packer) and
# x-artifacts.plugins. The checksum and the plugin file name (it embeds the plugin API version)
# only exist inside the release zip, so each zip is downloaded to read them.

set -e
set -u
set -o pipefail

archs="amd64 arm64"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

# <org>/<repo>=<version>, packer itself first
pins="hashicorp/packer=$(yq '.metadata.version' zarf.yaml)
$(yq '.x-artifacts.plugins | to_entries | .[] | (.key | sub("/"; "/packer-plugin-")) + "=" + .value' zarf.yaml)"

while IFS='=' read -r repo version; do
  org="${repo%%/*}"
  name="${repo#*/}"
  short="${name#packer-plugin-}"
  version="${version#v}"
  if [ "$org" = hashicorp ]; then
    url="https://releases.hashicorp.com/$name/$version"
    sums="${name}_${version}_SHA256SUMS"
  else
    url="https://github.com/$repo/releases/download/v$version"
    sums="${name}_v${version}_SHA256SUMS"
  fi
  curl -fsSL -o "$tmp/$sums" "$url/$sums"

  for arch in $archs; do
    # the published sums give the zip's name (GitHub-released ones embed the API version) and verify it
    line="$(grep "_linux_${arch}\.zip\$" "$tmp/$sums")"
    zip="${line##* }"
    echo "::debug::zip='${zip}'"
    curl -fsSL -o "$tmp/$zip" "$url/$zip"
    (cd "$tmp" && sha256sum -c --quiet - <<< "$line")
    bin="$(unzip -Z1 "$tmp/$zip" | grep -x 'packer\|packer-plugin-.*')"
    sum="$(unzip -p "$tmp/$zip" "$bin" | sha256sum | cut -d' ' -f1)"
    rm "$tmp/$zip"

    if [ "$name" = packer ]; then
      dest="~/.cache/packer/bin/packer"
      printf -- '- name: packer\n  description: The packer binary, installed to ~/.cache/packer/bin\n  optional: false\n' >> "$tmp/components.yml"
    else
      dest="~/.cache/packer/plugins/github.com/$org/$short/$bin"
      printf -- '- name: %s\n  description: The github.com/%s/%s plugin, installed under ~/.cache/packer/plugins\n  optional: true\n' "$short" "$org" "$short" >> "$tmp/components.yml"
    fi
    cat >> "$tmp/components.yml" <<YAML
  selector:
    architecture: $arch
  target:
    os: linux
  files:
    - source: $url/$zip
      extractPath: $bin
      checksum: sha256:$sum
      destination: $dest
      executable: true
YAML
    # packer refuses to load a plugin that has no <binary>_SHA256SUM file next to it
    [ "$name" = packer ] || cat >> "$tmp/components.yml" <<YAML
  actions:
    onDeploy:
      onSuccess:
        - description: Write the checksum file packer requires next to the plugin
          cmd: echo $sum > ${dest}_SHA256SUM
YAML
  done
done <<< "$pins"

files="$tmp/components.yml" yq -i '.components = load(strenv(files))' zarf.yaml
